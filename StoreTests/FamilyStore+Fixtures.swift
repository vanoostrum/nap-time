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

func day(_ year: Int, _ month: Int, _ day: Int) -> BirthDate {
  BirthDate(year: year, month: month, day: day)!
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
}
