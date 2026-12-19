import Core
import Foundation
import Testing

@Suite struct NudgeSyncTests {
  /// Criterion 18.
  @Test func syncReplacesTheNudgesAndKeepsOtherRequests() {
    let sleeps = seedSleeps(.week, childIDs: [0: milaChild.id])
    let new = NudgeSchedule.nudges(
      children: [milaChild], sleeps: sleeps, now: date("2026-11-08T12:00:00+01:00"), in: amsterdam
    ).prefix(2).map { $0 }
    #expect(new.count == 2)
    let pending = ["bedtime-A-2026-11-08", "long-sleep-S", "other-1"]
    let first = NudgeSync(pendingIDs: pending, nudges: new)
    #expect(first.idsToRemove == ["bedtime-A-2026-11-08", "long-sleep-S"])
    #expect(first.nudgesToAdd == new)
    let afterFirst = apply(first, to: pending)
    let second = NudgeSync(pendingIDs: afterFirst, nudges: new)
    #expect(apply(second, to: afterFirst).sorted() == afterFirst.sorted())
    #expect(afterFirst.contains("other-1"))
  }

  private func apply(_ sync: NudgeSync, to pending: [String]) -> [String] {
    pending.filter { !sync.idsToRemove.contains($0) } + sync.nudgesToAdd.map(\.id)
  }
}
