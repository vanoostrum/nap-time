import Foundation
import Testing

@testable import Core

@Suite struct SleepMergeTests {
  @Test func sleepsThatDoNotOverlapAreKept() {
    let sleeps = [
      ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00", .night, childID: mila),
      ended("2026-06-21T13:00:00+02:00", "2026-06-21T14:00:00+02:00", childID: mila),
    ]
    #expect(SleepMerge.merges(of: sleeps).isEmpty)
  }

  @Test func sleepsThatOnlyTouchAreKept() {
    let sleeps = [
      ended("2026-06-21T13:00:00+02:00", "2026-06-21T14:00:00+02:00", childID: mila),
      ended("2026-06-21T14:00:00+02:00", "2026-06-21T15:00:00+02:00", childID: mila),
    ]
    #expect(SleepMerge.merges(of: sleeps).isEmpty)
  }

  @Test func twoRunningSleepsKeepTheEarlierStartAndRun() {
    let first = runningSleep("2026-06-21T19:42:00+02:00", .night, childID: mila)
    let second = runningSleep("2026-06-21T19:44:00+02:00", .night, childID: mila)
    let merges = SleepMerge.merges(of: [second, first])
    #expect(merges == [SleepMerge.Merge(kept: first, deleted: [second.id])])
  }

  @Test func twoRunningSleepsWithEqualStartsKeepTheLowestID() {
    let low = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    let high = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    let a = Sleep(id: high, childID: mila, start: date("2026-06-21T19:42:00+02:00"), end: nil, kind: .night)
    let b = Sleep(id: low, childID: mila, start: date("2026-06-21T19:42:00+02:00"), end: nil, kind: .nap)
    #expect(SleepMerge.merges(of: [a, b]) == [SleepMerge.Merge(kept: b, deleted: [high])])
    #expect(SleepMerge.merges(of: [b, a]) == [SleepMerge.Merge(kept: b, deleted: [high])])
  }

  @Test func anEndedAndARunningSleepMergeIntoTheEndedOne() {
    let running = runningSleep("2026-06-21T19:42:00+02:00", .night, childID: mila)
    let finished = ended("2026-06-21T19:44:00+02:00", "2026-06-22T06:50:00+02:00", .night, childID: mila)
    let merges = SleepMerge.merges(of: [running, finished])
    var kept = running
    kept.end = date("2026-06-22T06:50:00+02:00")
    #expect(merges == [SleepMerge.Merge(kept: kept, deleted: [finished.id])])
  }

  @Test func twoEndedSleepsTakeTheLaterEnd() {
    let first = ended("2026-06-21T13:00:00+02:00", "2026-06-21T14:00:00+02:00", childID: mila)
    let second = ended("2026-06-21T13:30:00+02:00", "2026-06-21T15:00:00+02:00", childID: mila)
    var kept = first
    kept.end = second.end
    #expect(SleepMerge.merges(of: [first, second]) == [SleepMerge.Merge(kept: kept, deleted: [second.id])])
  }

  @Test func aMergedSleepCanBeLongerThan24Hours() {
    let night = ended("2026-06-20T19:00:00+02:00", "2026-06-21T08:00:00+02:00", .night, childID: noah)
    let nap = ended("2026-06-21T07:00:00+02:00", "2026-06-21T20:30:00+02:00", childID: noah)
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
    let a = ended("2026-06-21T12:00:00+02:00", "2026-06-21T13:00:00+02:00", childID: mila)
    let b = ended("2026-06-21T12:30:00+02:00", "2026-06-21T14:00:00+02:00", childID: mila)
    let c = ended("2026-06-21T13:30:00+02:00", "2026-06-21T15:00:00+02:00", childID: mila)
    let merges = SleepMerge.merges(of: [c, a, b])
    var kept = a
    kept.end = c.end
    #expect(merges == [SleepMerge.Merge(kept: kept, deleted: [b.id, c.id])])
  }

  @Test func aRunningSleepOverlapsEverySleepAfterItsStart() {
    let running = runningSleep("2026-06-21T12:00:00+02:00", childID: mila)
    let later = ended("2026-06-21T18:00:00+02:00", "2026-06-21T19:00:00+02:00", childID: mila)
    var kept = running
    kept.end = later.end
    #expect(SleepMerge.merges(of: [running, later]) == [SleepMerge.Merge(kept: kept, deleted: [later.id])])
  }

  @Test func twoChildrenWithOneRunningSleepEachAreKept() {
    let sleeps = [
      runningSleep("2026-06-21T19:42:00+02:00", .night, childID: mila),
      runningSleep("2026-06-21T19:44:00+02:00", .night, childID: noah),
    ]
    #expect(SleepMerge.merges(of: sleeps).isEmpty)
  }
}
