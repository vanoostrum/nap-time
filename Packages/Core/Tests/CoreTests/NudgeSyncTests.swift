import Foundation
import Testing

@testable import Core

@Suite struct NudgeSyncTests {
  /// Criterion 18.
  @Test func syncReplacesTheNudgesAndKeepsOtherRequests() {
    let new = [bedtimeNudge(evening: day(2026, 11, 8)), bedtimeNudge(evening: day(2026, 11, 9))]
    let pending = ["bedtime-A-2026-11-08", "long-sleep-S", "other-1"]
    let first = NudgeSync(pendingIDs: pending, nudges: new)
    #expect(first.idsToRemove == ["bedtime-A-2026-11-08", "long-sleep-S"])
    #expect(first.nudgesToAdd == new)
    let afterFirst = apply(first, to: pending)
    let second = NudgeSync(pendingIDs: afterFirst, nudges: new)
    #expect(apply(second, to: afterFirst).sorted() == afterFirst.sorted())
    #expect(afterFirst.contains("other-1"))
  }

  private let childID = UUID()

  private func bedtimeNudge(evening: CalendarDate) -> Nudge {
    Nudge(
      id: NudgeID.bedtime(childID: childID, evening: evening), fireDate: date("2026-11-08T19:15:00+01:00"),
      kind: .bedtime, childID: childID, title: "Bedtime", body: "Bedtime is near.")
  }

  private func apply(_ sync: NudgeSync, to pending: [String]) -> [String] {
    pending.filter { !sync.idsToRemove.contains($0) } + sync.nudgesToAdd.map(\.id)
  }
}
