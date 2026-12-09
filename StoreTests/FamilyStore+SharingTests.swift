import CloudKit
import Core
import CoreData
import Foundation
import Testing

@testable import NapTimeStore

/// The family store with two in-memory stores: the seeds of sharing, where children and sleeps go, the order of
/// the children, the merge of overlapping sleeps, and the moves into the share.
@Suite struct FamilyStoreSharingTests {
  @Test @MainActor func eachSeedSetsItsSharingState() async throws {
    for seed in [
      Seed.family, .shared, .invited, .partner, .noICloud, .joining, .joined, .duplicateRunning, .overlapping,
    ] {
      let store = try await load(seed)
      #expect(store.sharing == seed.sharing, "\(seed)")
    }
  }

  @Test @MainActor func onThePartnerPhoneLouIsOnlyOnThisPhoneAndListedLast() async throws {
    let store = try await load(.partner)

    #expect(store.children.map(\.name) == ["Mila", "Noah", "Lou"])
    let lou = try store.child(named: "Lou")
    #expect(store.onlyOnThisPhone == [lou.id])
    #expect(store.sharedStoreChildren.map(\.name) == ["Mila", "Noah"])
  }

  @Test @MainActor func onThePartnerPhoneANewChildGoesIntoTheSharedStore() async throws {
    let store = try await load(.partner)

    let kai = try await store.add(name: "Kai", birthDate: day(2025, 1, 2), photo: nil)

    #expect(!store.onlyOnThisPhone.contains(kai.id))
    #expect(store.children.map(\.name) == ["Mila", "Noah", "Kai", "Lou"])
    #expect(store.sharedStoreChildren.map(\.name) == ["Mila", "Noah", "Kai"])
  }

  @Test @MainActor func onThePartnerPhoneASleepGoesIntoTheStoreOfItsChild() async throws {
    let store = try await load(.partner)
    let mila = try store.child(named: "Mila")
    let lou = try store.child(named: "Lou")

    try store.startSleep(childID: mila.id, at: date("2026-06-21T09:00:00+02:00"), kind: .nap)
    try store.startSleep(childID: lou.id, at: date("2026-06-21T09:00:00+02:00"), kind: .nap)

    let milas = try #require(store.runningSleep(of: mila))
    let lous = try #require(store.runningSleep(of: lou))
    #expect(try !store.isOnlyOnThisPhone(sleepID: milas.id))
    #expect(try store.isOnlyOnThisPhone(sleepID: lous.id))
  }

  @Test @MainActor func onThePartnerPhoneSaveSleepKeepsEachSleepInTheStoreOfItsChild() async throws {
    let store = try await load(.partner)
    for (name, onlyHere) in [("Mila", false), ("Lou", true)] {
      let child = try store.child(named: name)
      let new = Sleep(
        id: UUID(), childID: child.id, start: date("2026-06-21T08:00:00+02:00"),
        end: date("2026-06-21T09:00:00+02:00"), kind: .nap)

      try store.saveSleep(new)
      #expect(try store.isOnlyOnThisPhone(sleepID: new.id) == onlyHere, "new sleep of \(name)")

      var edited = new
      edited.end = date("2026-06-21T09:30:00+02:00")
      try store.saveSleep(edited)
      #expect(try store.isOnlyOnThisPhone(sleepID: new.id) == onlyHere, "edited sleep of \(name)")
      #expect(store.sleeps(of: child.id).filter { $0.id == new.id }.map(\.end) == [edited.end])
    }
  }

  @Test @MainActor func onThePartnerPhoneDeleteSleepDeletesASleepFromTheStoreOfItsChild() async throws {
    let store = try await load(.partner)
    for name in ["Mila", "Lou"] {
      let child = try store.child(named: name)
      let new = Sleep(
        id: UUID(), childID: child.id, start: date("2026-06-21T08:00:00+02:00"),
        end: date("2026-06-21T09:00:00+02:00"), kind: .nap)
      try store.saveSleep(new)

      try store.deleteSleep(id: new.id)

      #expect(!store.sleeps(of: child.id).contains { $0.id == new.id }, "sleep of \(name)")
    }
  }

  @Test @MainActor func onTheOwnerPhoneNothingIsOnlyOnThisPhone() async throws {
    let store = try await load(.family)
    let mila = try store.child(named: "Mila")

    try store.startSleep(childID: mila.id, at: date("2026-06-21T09:00:00+02:00"), kind: .nap)

    #expect(store.onlyOnThisPhone.isEmpty)
    let started = try #require(store.runningSleep(of: mila))
    #expect(try !store.isOnlyOnThisPhone(sleepID: started.id))
    #expect(store.children.map(\.name) == ["Mila", "Noah"])
  }

  @Test @MainActor func twoRunningSleepsFromTwoPhonesMergeIntoTheEarlierOne() async throws {
    let store = try await load(.duplicateRunning, now: "2026-06-22T07:30:00+02:00")
    let mila = try store.child(named: "Mila")

    let running = store.sleeps(of: mila.id).filter(\.isRunning)
    #expect(running.map(\.start) == [date("2026-06-21T19:42:00+02:00")])
    #expect(store.sleeps(of: mila.id).count == 2)
  }

  @Test @MainActor func overlappingSleepsMergeIntoOne() async throws {
    let store = try await load(.overlapping, now: "2026-06-22T07:30:00+02:00")
    let mila = try store.child(named: "Mila")

    let milas = store.sleeps(of: mila.id)
    #expect(milas.filter(\.isRunning).isEmpty)
    #expect(milas.first?.start == date("2026-06-21T19:42:00+02:00"))
    #expect(milas.first?.end == date("2026-06-22T06:50:00+02:00"))
    #expect(milas.count == 2)
  }

  @Test @MainActor func aMergedSleepCanPass24Hours() async throws {
    let store = try await load(.overlapping, now: "2026-06-22T07:30:00+02:00")
    let noah = try store.child(named: "Noah")

    let noahs = store.sleeps(of: noah.id)
    #expect(noahs.count == 1)
    #expect(noahs.first?.kind == .night)
    #expect(noahs.first?.start == date("2026-06-20T19:00:00+02:00"))
    #expect(noahs.first?.end == date("2026-06-21T20:30:00+02:00"))
  }

  @Test @MainActor func aSyncedOverlappingNapMergesOnTheNextStoreChange() async throws {
    let store = try await load(.family, now: "2026-06-22T07:30:00+02:00")
    let mila = try store.child(named: "Mila")

    try store.insertAsIfSynced(
      Sleep(
        id: UUID(), childID: mila.id, start: date("2026-06-21T13:00:00+02:00"), end: date("2026-06-21T14:00:00+02:00"),
        kind: .nap))
    try store.insertAsIfSynced(
      Sleep(
        id: UUID(), childID: mila.id, start: date("2026-06-21T13:30:00+02:00"), end: date("2026-06-21T15:00:00+02:00"),
        kind: .nap))
    await store.refresh()

    let naps = store.sleeps(of: mila.id).filter { $0.kind == .nap }
    #expect(naps.map(\.start) == [date("2026-06-21T13:00:00+02:00")])
    #expect(naps.map(\.end) == [date("2026-06-21T15:00:00+02:00")])
  }

  @Test @MainActor func aSleepThatFailedToMoveIntoTheShareMovesOnTheNextStoreChange() async throws {
    let seam = RecordingShareMoving(failures: 1)
    let store = try await load(.shared, shareMoving: seam)
    #expect(seam.attempts == 0, "The seed loads with no move")
    seam.share(everythingIn: store)
    let mila = try store.child(named: "Mila")

    try store.startSleep(childID: mila.id, at: date("2026-06-21T09:00:00+02:00"), kind: .nap)
    let sleep = try #require(store.runningSleep(of: mila))
    await store.refresh()

    #expect(seam.attempts == 2)
    #expect(seam.moved == [sleep.id])
    await store.refresh()
    #expect(seam.attempts == 2, "Nothing is left to move")
  }

  @Test @MainActor func onTheOwnerPhoneANewChildMovesIntoTheShare() async throws {
    let seam = RecordingShareMoving(failures: 0)
    let store = try await load(.shared, shareMoving: seam)
    seam.share(everythingIn: store)

    let kai = try await store.add(name: "Kai", birthDate: day(2025, 1, 2), photo: nil)
    await store.refresh()

    #expect(seam.moved == [kai.id])
  }

  @Test @MainActor func withNoShareNothingMoves() async throws {
    let seam = RecordingShareMoving(failures: 0)
    let store = try await load(.family, shareMoving: seam)
    let mila = try store.child(named: "Mila")

    try store.startSleep(childID: mila.id, at: date("2026-06-21T09:00:00+02:00"), kind: .nap)
    await store.refresh()

    #expect(seam.attempts == 0)
  }

  @Test(arguments: [RecordingShareMoving.Read.hasShare, .isInShare])
  @MainActor func aSeamThatCannotReadTheShareMovesNothingUntilTheNextStoreChange(
    read: RecordingShareMoving.Read
  ) async throws {
    let seam = RecordingShareMoving(failures: 0)
    let store = try await load(.shared, shareMoving: seam)
    seam.share(everythingIn: store)
    var calls = 0
    store.onSave = { calls += 1 }
    let mila = try store.child(named: "Mila")
    seam.failingRead = read

    // The save runs a store change, whose read throws. The next store change moves the sleep.
    try store.startSleep(childID: mila.id, at: date("2026-06-21T09:00:00+02:00"), kind: .nap)
    let sleep = try #require(store.runningSleep(of: mila))
    await store.refresh()

    #expect(seam.failingRead == nil, "The read threw once")
    #expect(seam.attempts == 1, "The store change with the failed read moved nothing")
    #expect(seam.moved == [sleep.id])
    #expect(calls == 2, "The save and the one move: no call for the failed read")
  }

  // MARK: --fail-writes

  @Test @MainActor func withFailWritesEachSeedLoadsAsWithout() async throws {
    for seed in Seed.allCases {
      let plain = try await load(seed)
      let failing = try await load(seed, failsWrites: true)

      #expect(failing.children.map(\.name) == plain.children.map(\.name), "\(seed)")
      #expect(failing.children.map(\.birthDate) == plain.children.map(\.birthDate), "\(seed)")
      #expect(sleepFields(of: failing) == sleepFields(of: plain), "\(seed)")
      #expect(failing.sharing == plain.sharing, "\(seed)")
    }
    let overlapping = try await load(.overlapping, failsWrites: true)
    #expect(SleepMerge.merges(of: overlapping.sleeps).isEmpty, "The overlapping seed loads merged")
  }

  @Test(arguments: [false, true])
  @MainActor func inTestModeTheSharingWritesThrowAfterTheStoreChange(failsWrites: Bool) async throws {
    let expected = failsWrites ? FamilyStoreError.writeFailedInTestMode : .sharingNeedsCloudKit
    let share = CKShare(recordZoneID: CKRecordZone.ID(zoneName: "Family"))
    for write in [SharingWrite.persistUpdatedShare, .didStopSharing] {
      let store = try await load(.family, now: "2026-06-22T07:30:00+02:00", failsWrites: failsWrites)
      let mila = try store.child(named: "Mila")
      // Two overlapping naps, as from the other phone: only the work of a store change merges them.
      for (start, end) in [("13:00", "14:00"), ("13:30", "15:00")] {
        try store.insertAsIfSynced(
          Sleep(
            id: UUID(), childID: mila.id, start: date("2026-06-21T\(start):00+02:00"),
            end: date("2026-06-21T\(end):00+02:00"), kind: .nap))
      }

      await #expect(throws: expected, "\(write)") {
        switch write {
        case .persistUpdatedShare: try await store.persistUpdatedShare(share)
        case .didStopSharing: try await store.didStopSharing()
        }
      }

      // The store change reloads both naps. It merges them, but with --fail-writes the merge save throws too.
      let naps = store.sleeps(of: mila.id).filter { $0.kind == .nap }
      #expect(naps.count == (failsWrites ? 2 : 1), "\(write) ran the store change")
    }
  }

  // MARK: Helpers

  private enum SharingWrite {
    case persistUpdatedShare
    case didStopSharing
  }

  /// The start, end, and kind of each sleep, newest first: two loads give their sleeps new ids.
  @MainActor private func sleepFields(of store: FamilyStore) -> [String] {
    store.sleeps.map { "\($0.start) \(String(describing: $0.end)) \($0.kind)" }
  }
}
