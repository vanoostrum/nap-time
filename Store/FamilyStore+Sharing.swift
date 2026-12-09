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
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
      container.share(objects, to: nil) { _, _, _, error in
        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
      }
    }
    guard let made = try container.fetchShares(in: privateStore).first else { throw FamilyStoreError.noShare }
    made[CKShare.SystemFieldKey.title] = Self.shareTitle
    made.publicPermission = .none
    return made
  }

  /// Joins the family of an opened invite: accepts the share into the shared store, then updates `sharing`.
  public func acceptShare(_ metadata: CKShare.Metadata) async throws {
    guard mode.isCloudKitEnabled else { throw FamilyStoreError.sharingNeedsCloudKit }
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
      container.acceptShareInvitations(from: [metadata], into: sharedStore) { _, error in
        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
      }
    }
    await processStoreChange()
    onSave?()
  }

  /// Saves a change that the iCloud sharing sheet made to the share, such as a new participant.
  public func persistUpdatedShare(_ share: CKShare) async {
    let store = sharing.isJoined ? sharedStore : privateStore
    do {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
        container.persistUpdatedShare(share, in: store) { _, error in
          if let error { continuation.resume(throwing: error) } else { continuation.resume() }
        }
      }
    } catch {
      Self.logger.error("Saving the share failed: \(String(describing: error), privacy: .public)")
    }
    await processStoreChange()
  }

  /// After the iCloud sharing sheet stopped sharing. On a phone that joined a family, the partner left it: the
  /// family's children and sleeps leave this phone. On the owner's phone, the children stay.
  public func didStopSharing() async {
    if sharing.isJoined, let share = try? container.fetchShares(in: sharedStore).first {
      do {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
          container.purgeObjectsAndRecordsInZone(with: share.recordID.zoneID, in: sharedStore) { _, error in
            if let error { continuation.resume(throwing: error) } else { continuation.resume() }
          }
        }
      } catch {
        Self.logger.error("Leaving the family failed: \(String(describing: error), privacy: .public)")
      }
    }
    await processStoreChange()
  }

  /// While this phone owns a share, moves every child and sleep that is not in the share yet into it. A move that
  /// fails waits for the next store change.
  func moveIntoShare() async {
    guard !sharing.isJoined, shareMoving.hasShare else { return }
    do {
      let objects = (try fetchObjects(Key.entity, in: privateStore) + fetchObjects(SleepKey.entity, in: privateStore))
        .filter { !shareMoving.isInShare($0) }
      guard !objects.isEmpty else { return }
      try await shareMoving.moveIntoShare(objects)
      reload()
      onSave?()
    } catch {
      Self.logger.error("Moving into the share failed: \(String(describing: error), privacy: .public)")
    }
  }

  /// `sharing` from the shares in both stores and the iCloud account.
  func refreshSharing() async {
    let hasAccount = await Self.hasICloudAccount()
    let share =
      (try? container.fetchShares(in: sharedStore).first) ?? (try? container.fetchShares(in: privateStore).first)
    let facts = ShareFacts(hasICloudAccount: hasAccount, share: share.map(Self.facts(of:)))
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

  private static func hasICloudAccount() async -> Bool {
    await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
      CKContainer(identifier: cloudKitContainerIdentifier).accountStatus { status, _ in
        continuation.resume(returning: status == .available)
      }
    }
  }
}
