import CloudKit
import Core
import CoreData
import Foundation

/// The family share: sharing, joining, leaving, the sharing state, and the moves into the share.
extension FamilyStore {
  /// The family share: the share that this phone joined, the share that this phone owns, or a new share of every
  /// child. On a phone that joined a family it never makes one. Test mode has no CloudKit, so it always throws.
  public func share() async throws -> CKShare {
    guard mode.isCloudKitEnabled else { throw FamilyStoreError.sharingNeedsCloudKit }
    if let joined = try container.fetchShares(in: sharedStore).first { return joined }
    if let owned = try container.fetchShares(in: privateStore).first { return owned }
    guard !sharing.isJoined else { throw FamilyStoreError.noShare }
    let objects = try fetchObjects(Key.entity, in: privateStore)
    _ = try await container.share(objects, to: nil)
    guard let made = try container.fetchShares(in: privateStore).first else { throw FamilyStoreError.noShare }
    made[CKShare.SystemFieldKey.title] = Self.shareTitle
    made.publicPermission = .none
    return made
  }

  /// Joins the family of an opened invite: accepts the share into the shared store, then updates `sharing`.
  public func acceptShare(_ metadata: CKShare.Metadata) async throws {
    guard mode.isCloudKitEnabled else { throw FamilyStoreError.sharingNeedsCloudKit }
    _ = try await container.acceptShareInvitations(from: [metadata], into: sharedStore)
    await processStoreChange()
    onSave?()
  }

  /// Saves a change that the iCloud sharing sheet made to the share, such as a new participant. Throws when the save
  /// fails, and always in test mode.
  public func persistUpdatedShare(_ share: CKShare) async throws {
    try await writeShare {
      _ = try await container.persistUpdatedShare(share, in: sharing.isJoined ? sharedStore : privateStore)
    }
  }

  /// After the iCloud sharing sheet stopped sharing. On a phone that joined a family, the partner left it: the
  /// family's children and sleeps leave this phone. On the owner's phone, the children stay. Throws when leaving
  /// fails, so the family's data is still on this phone, and always in test mode.
  public func didStopSharing() async throws {
    try await writeShare {
      guard sharing.isJoined, let share = try container.fetchShares(in: sharedStore).first else { return }
      _ = try await container.purgeObjectsAndRecordsInZone(with: share.recordID.zoneID, in: sharedStore)
    }
  }

  /// Runs a write of the iCloud sharing sheet, then the work of a store change, also when the write throws. In test
  /// mode the write throws before it reaches CloudKit: `writeFailedInTestMode` with `--fail-writes`, else
  /// `sharingNeedsCloudKit`.
  private func writeShare(_ write: () async throws -> Void) async throws {
    var failure: (any Error)?
    do {
      try throwIfWritesFail()
      guard mode.isCloudKitEnabled else { throw FamilyStoreError.sharingNeedsCloudKit }
      try await write()
    } catch {
      failure = error
    }
    await processStoreChange()
    if let failure { throw failure }
  }

  /// While this phone owns a share, moves every child and sleep that is not in the share yet into it. A move that
  /// fails, or a seam that cannot read the share, is logged and waits for the next store change.
  func moveIntoShare() async {
    guard let shareMoving, !sharing.isJoined else { return }
    do {
      guard try shareMoving.hasShare else { return }
      let objects = try (fetchObjects(Key.entity, in: privateStore) + fetchObjects(SleepKey.entity, in: privateStore))
        .filter { try !shareMoving.isInShare($0) }
      guard !objects.isEmpty else { return }
      try await shareMoving.moveIntoShare(objects)
      reload()
      onSave?()
    } catch {
      Self.logger.failure("Moving into the share failed", error: error)
    }
  }

  /// `sharing` from the shares in both stores and the iCloud account. A read that fails is logged, and `sharing`
  /// stays as it is.
  func refreshSharing() async {
    let facts: ShareFacts
    do {
      let hasAccount = try await Self.hasICloudAccount()
      // The share that this phone joined comes first, then the share that it owns.
      let share = try (container.fetchShares(in: sharedStore) + container.fetchShares(in: privateStore)).first
      facts = ShareFacts(hasICloudAccount: hasAccount, share: share.map(Self.facts(of:)))
    } catch {
      Self.logger.failure("Reading the sharing state failed", error: error)
      return
    }
    let new = FamilySharing(facts)
    if new != sharing {
      sharing = new
      onSave?()
    }
  }

  private static func facts(of share: CKShare) -> ShareFacts.Share {
    let isOwnedByMe = share.currentUserParticipant?.role == .owner
    let participants = share.participants.filter { $0.role != .owner }.map { participant in
      ShareFacts.Participant(
        accepted: participant.acceptanceStatus == .accepted,
        givenName: participant.userIdentity.nameComponents?.givenName)
    }
    return ShareFacts.Share(
      isOwnedByMe: isOwnedByMe, ownerGivenName: share.owner.userIdentity.nameComponents?.givenName,
      participants: participants)
  }

  private static func hasICloudAccount() async throws -> Bool {
    try await CKContainer(identifier: cloudKitContainerIdentifier).accountStatus() == .available
  }
}
