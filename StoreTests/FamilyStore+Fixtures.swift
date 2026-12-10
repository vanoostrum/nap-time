import Core
import Foundation
import Testing

@testable import NapTimeStore

// The shared helpers of the store tests: dates, birthdates, loading a store, and finding a child or a sleep.

func date(_ iso: String) -> Date {
  let formatter = ISO8601DateFormatter()
  formatter.formatOptions = [.withInternetDateTime]
  return formatter.date(from: iso)!
}

func day(_ year: Int, _ month: Int, _ day: Int) -> CalendarDate {
  CalendarDate(year: year, month: month, day: day)!
}

/// A test-mode store with the seed, the clock at `now`, and `--fail-writes` when `failsWrites` is true. With a fake
/// sharing seam it loads through the internal `load`, as the **Test seam** rule in `CLAUDE.md` allows; without one,
/// through the public `load`.
@MainActor func load(
  _ seed: Seed = .none, now: String? = nil, failsWrites: Bool = false, shareMoving: RecordingShareMoving? = nil
) async throws -> FamilyStore {
  let standard = TestEnvironment.standard
  let environment = TestEnvironment(
    now: now.map(date) ?? standard.now, timeZone: standard.timeZone, seed: seed, failsWrites: failsWrites)
  guard let shareMoving else { return try await FamilyStore.load(.test(environment)) }
  return try await FamilyStore.load(
    .test(environment), appGroupContainerURL: nil, seedPhoto: { _ in nil }, shareMoving: shareMoving)
}

extension FamilyStore {
  func child(named name: String) throws -> Child {
    let child = children.first { $0.name == name }
    return try #require(child)
  }

  func runningSleep(of child: Child) -> Sleep? {
    sleeps(of: child.id).first(where: \.isRunning)
  }

  /// Two overlapping naps of the child, 13:00 to 14:00 and 13:30 to 15:00 on 21 June 2026, as if they came from the
  /// other phone: only the work of a store change merges them into one nap from 13:00 to 15:00.
  func insertOverlappingNaps(of child: Child) throws {
    for (start, end) in [("13:00", "14:00"), ("13:30", "15:00")] {
      try insertAsIfSynced(
        Sleep(
          id: UUID(), childID: child.id, start: date("2026-06-21T\(start):00+02:00"),
          end: date("2026-06-21T\(end):00+02:00"), kind: .nap))
    }
  }
}
