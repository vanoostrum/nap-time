import Foundation
import Testing

@testable import Core

@Suite struct SleptTodayTests {
  private let child = UUID()

  /// Criterion 6 and review focus 5.
  @Test func sleptTodayCountsASleepAcross18WholeForTheDayItStartsIn() {
    // A nap from 17:00 to 18:30 counts 1 h 30 m for 21 June, and nothing for 22 June.
    let nap = sleep("2026-06-21T17:00:00+02:00", "2026-06-21T18:30:00+02:00")
    #expect(SleptToday.total(of: [nap], now: date("2026-06-21T18:45:00+02:00"), in: amsterdam) == 5400)
    #expect(SleptToday.total(of: [nap], now: date("2026-06-21T23:50:00+02:00"), in: amsterdam) == 5400)
    let night = sleep("2026-06-21T19:00:00+02:00", "2026-06-22T07:00:00+02:00")
    #expect(SleptToday.total(of: [nap, night], now: date("2026-06-22T08:00:00+02:00"), in: amsterdam) == 12 * 3600)
  }

  @Test func inTheEveningSleptTodayCountsTheSleepDayThatJustEnded() {
    let lastNight = sleep("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00")
    let tonight = sleep("2026-06-21T19:42:00+02:00", "2026-06-21T21:56:00+02:00")
    let total = SleptToday.total(of: [lastNight, tonight], now: date("2026-06-21T21:56:00+02:00"), in: amsterdam)
    #expect(total == 11 * 3600 + 10 * 60)
  }

  @Test func aRunningSleepCountsUntilNow() {
    let lastNight = sleep("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00")
    let nap = sleep("2026-06-21T13:05:00+02:00", nil)
    let total = SleptToday.total(of: [lastNight, nap], now: date("2026-06-21T13:50:00+02:00"), in: amsterdam)
    #expect(total == 11 * 3600 + 55 * 60)
  }

  @Test func totalsAcrossTheClockChangesAreTheRealTimeAsleep() {
    // Winter time: 03:00 becomes 02:00 on 25 October 2026, so 20:00 to 07:00 is 12 hours.
    let autumn = sleep("2026-10-24T20:00:00+02:00", "2026-10-25T07:00:00+01:00")
    #expect(SleptToday.total(of: [autumn], now: date("2026-10-25T09:00:00+01:00"), in: amsterdam) == 12 * 3600)
    // Summer time: 02:00 becomes 03:00 on 29 March 2026, so 20:00 to 07:00 is 10 hours.
    let spring = sleep("2026-03-28T20:00:00+01:00", "2026-03-29T07:00:00+02:00")
    #expect(SleptToday.total(of: [spring], now: date("2026-03-29T09:00:00+02:00"), in: amsterdam) == 10 * 3600)
    // A nap across 18:00 on the day of the change counts whole for the day it starts in.
    let nap = sleep("2026-10-25T17:30:00+01:00", "2026-10-25T18:30:00+01:00")
    #expect(SleptToday.total(of: [nap], now: date("2026-10-25T18:45:00+01:00"), in: amsterdam) == 3600)
    #expect(
      ChildStatus(sleeps: [autumn], now: date("2026-10-25T07:00:00+01:00"), in: amsterdam).line
        == "since 07:00 · 12 h 00 m slept today")
  }

  private func sleep(_ start: String, _ end: String?, kind: SleepKind = .nap) -> Sleep {
    Sleep(id: UUID(), childID: child, start: date(start), end: end.map(date), kind: kind)
  }

  /// A 17:30 → 18:30 nap is a nap, and counts its full 1 h for the sleep day it starts in (ADR 0006).
  @Test func aNapFrom1730To1830CountsWholeForTheSleepDayItStartsIn() {
    let values = SleepStartValues.today(now: date("2026-06-21T18:30:00+02:00"), in: amsterdam)
    #expect(values.kind == .nap)
    let nap = Sleep(id: UUID(), childID: child, start: values.fellAsleep, end: values.wokeUp, kind: values.kind)
    #expect(SleepSaveRule.problem(of: nap, among: [], now: date("2026-06-21T18:30:00+02:00")) == nil)
    #expect(SleptToday.total(of: [nap], now: date("2026-06-21T20:00:00+02:00"), in: amsterdam) == 3600)
    #expect(SleptToday.total(of: [nap], now: date("2026-06-22T10:00:00+02:00"), in: amsterdam) == 0)
  }
}
