import Foundation
import Testing

@testable import Core

@Suite struct SleepMergeTests {
  private let mila = UUID()

  private let noah = UUID()

  private func sleep(_ start: String, _ end: String?, _ kind: SleepKind = .night, child: UUID? = nil, id: UUID = UUID())

    -> Sleep
  {
    Sleep(id: id, childID: child ?? mila, start: date(start), end: end.map(date), kind: kind)
  }

  @Test func sleepsThatDoNotOverlapAreKept() {
    let sleeps = [
      sleep("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00"),
      sleep("2026-06-21T13:00:00+02:00", "2026-06-21T14:00:00+02:00", .nap),
    ]
    #expect(SleepMerge.merges(of: sleeps).isEmpty)
  }

  @Test func sleepsThatOnlyTouchAreKept() {
    let sleeps = [
      sleep("2026-06-21T13:00:00+02:00", "2026-06-21T14:00:00+02:00", .nap),
      sleep("2026-06-21T14:00:00+02:00", "2026-06-21T15:00:00+02:00", .nap),
    ]
    #expect(SleepMerge.merges(of: sleeps).isEmpty)
  }

  @Test func twoRunningSleepsKeepTheEarlierStartAndRun() {
    let first = sleep("2026-06-21T19:42:00+02:00", nil)
    let second = sleep("2026-06-21T19:44:00+02:00", nil)
    let merges = SleepMerge.merges(of: [second, first])
    #expect(merges == [SleepMerge.Merge(kept: first, deleted: [second.id])])
  }

  @Test func twoRunningSleepsWithEqualStartsKeepTheLowestID() {
    let low = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    let high = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    let a = sleep("2026-06-21T19:42:00+02:00", nil, id: high)
    let b = sleep("2026-06-21T19:42:00+02:00", nil, .nap, id: low)
    #expect(SleepMerge.merges(of: [a, b]) == [SleepMerge.Merge(kept: b, deleted: [high])])
    #expect(SleepMerge.merges(of: [b, a]) == [SleepMerge.Merge(kept: b, deleted: [high])])
  }

  @Test func anEndedAndARunningSleepMergeIntoTheEndedOne() {
    let running = sleep("2026-06-21T19:42:00+02:00", nil)
    let ended = sleep("2026-06-21T19:44:00+02:00", "2026-06-22T06:50:00+02:00")
    let merges = SleepMerge.merges(of: [running, ended])
    var kept = running
    kept.end = date("2026-06-22T06:50:00+02:00")
    #expect(merges == [SleepMerge.Merge(kept: kept, deleted: [ended.id])])
  }

  @Test func twoEndedSleepsTakeTheLaterEnd() {
    let first = sleep("2026-06-21T13:00:00+02:00", "2026-06-21T14:00:00+02:00", .nap)
    let second = sleep("2026-06-21T13:30:00+02:00", "2026-06-21T15:00:00+02:00", .nap)
    var kept = first
    kept.end = second.end
    #expect(SleepMerge.merges(of: [first, second]) == [SleepMerge.Merge(kept: kept, deleted: [second.id])])
  }

  @Test func aMergedSleepCanBeLongerThan24Hours() {
    let night = sleep("2026-06-20T19:00:00+02:00", "2026-06-21T08:00:00+02:00", child: noah)
    let nap = sleep("2026-06-21T07:00:00+02:00", "2026-06-21T20:30:00+02:00", .nap, child: noah)
    let merges = SleepMerge.merges(of: [nap, night])
    #expect(merges.count == 1)
    #expect(merges[0].kept.id == night.id)
    #expect(merges[0].kept.kind == .night)
    #expect(merges[0].kept.start == date("2026-06-20T19:00:00+02:00"))
    #expect(merges[0].kept.end == date("2026-06-21T20:30:00+02:00"))
    #expect(merges[0].kept.end!.timeIntervalSince(merges[0].kept.start) == 25.5 * 3600)
    #expect(merges[0].deleted == [nap.id])
  }

  @Test func aChainOfThreeSleepsIsOneGroup() {
    let a = sleep("2026-06-21T12:00:00+02:00", "2026-06-21T13:00:00+02:00", .nap)
    let b = sleep("2026-06-21T12:30:00+02:00", "2026-06-21T14:00:00+02:00", .nap)
    let c = sleep("2026-06-21T13:30:00+02:00", "2026-06-21T15:00:00+02:00", .nap)
    let merges = SleepMerge.merges(of: [c, a, b])
    var kept = a
    kept.end = c.end
    #expect(merges == [SleepMerge.Merge(kept: kept, deleted: [b.id, c.id])])
  }

  @Test func aRunningSleepOverlapsEverySleepAfterItsStart() {
    let running = sleep("2026-06-21T12:00:00+02:00", nil, .nap)
    let later = sleep("2026-06-21T18:00:00+02:00", "2026-06-21T19:00:00+02:00", .nap)
    var kept = running
    kept.end = later.end
    #expect(SleepMerge.merges(of: [running, later]) == [SleepMerge.Merge(kept: kept, deleted: [later.id])])
  }

  @Test func twoChildrenWithOneRunningSleepEachAreKept() {
    let sleeps = [
      sleep("2026-06-21T19:42:00+02:00", nil, child: mila),
      sleep("2026-06-21T19:44:00+02:00", nil, child: noah),
    ]
    #expect(SleepMerge.merges(of: sleeps).isEmpty)
  }
}
