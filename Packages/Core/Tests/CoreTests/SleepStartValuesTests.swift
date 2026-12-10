import Foundation
import Testing

@testable import Core

@Suite struct SleepStartValuesTests {
  private let child = UUID()
  private let now = date("2026-06-21T10:00:00+02:00")

  @Test func onTheCurrentDayTheStartValuesComeFromNow() {
    let now = date("2026-11-11T10:07:00+01:00")
    let values = DaySheet.startValues(on: SleepDay(containing: now, in: amsterdam), now: now, in: amsterdam)
    #expect(values == SleepStartValues.today(now: now, in: amsterdam))
    #expect(values.fellAsleep == date("2026-11-11T09:05:00+01:00"))
    #expect(values.wokeUp == date("2026-11-11T10:05:00+01:00"))
    #expect(values.kind == .nap)
  }

  /// Criterion 10.
  @Test func onTheCurrentDayAt1830TheStartValuesStartInThePreviousSleepDay() {
    let now = date("2026-11-11T18:30:00+01:00")
    let today = SleepDay(containing: now, in: amsterdam)
    #expect(today.name == day(2026, 11, 12))
    let values = DaySheet.startValues(on: today, now: now, in: amsterdam)
    #expect(values.fellAsleep == date("2026-11-11T17:30:00+01:00"))
    #expect(values.wokeUp == date("2026-11-11T18:30:00+01:00"))
    let previous = SleepDay(named: day(2026, 11, 11))
    #expect(previous.sleeps(startingIn: [sleep(values)], in: amsterdam).count == 1)
    #expect(today.sleeps(startingIn: [sleep(values)], in: amsterdam).isEmpty)
  }

  @Test(arguments: [
    ("10:00", "2026-11-03T09:00:00+01:00", "2026-11-03T10:00:00+01:00", SleepKind.nap),
    ("18:00", "2026-11-03T17:00:00+01:00", "2026-11-03T18:00:00+01:00", SleepKind.nap),
    ("18:04", "2026-11-03T17:00:00+01:00", "2026-11-03T18:00:00+01:00", SleepKind.nap),
    // Review focus 3: the evening that opens the sleep day, not the day after it.
    ("20:10", "2026-11-02T19:10:00+01:00", "2026-11-02T20:10:00+01:00", SleepKind.night),
  ])
  func onAPastDayTheWholeSleepLiesInsideThatDay(clock: String, fellAsleep: String, wokeUp: String, kind: SleepKind) {
    let now = date("2026-11-08T\(clock):00+01:00")
    let values = DaySheet.startValues(on: tuesday, now: now, in: amsterdam)
    #expect(values == SleepStartValues.on(tuesday, now: now, in: amsterdam))
    #expect(values.fellAsleep == date(fellAsleep))
    #expect(values.wokeUp == date(wokeUp))
    #expect(values.kind == kind)
    #expect(tuesday.sleeps(startingIn: [sleep(values)], in: amsterdam).count == 1)
  }

  private var tuesday: SleepDay { SleepDay(named: day(2026, 11, 3)) }

  private func sleep(_ values: SleepStartValues) -> Sleep {
    Sleep(id: UUID(), childID: child, start: values.fellAsleep, end: values.wokeUp, kind: values.kind)
  }

  @Test(arguments: [
    ("2026-06-21T10:00:00+02:00", "2026-06-21T09:00:00+02:00", "2026-06-21T10:00:00+02:00", SleepKind.nap),
    ("2026-06-21T10:04:59+02:00", "2026-06-21T09:00:00+02:00", "2026-06-21T10:00:00+02:00", .nap),
    ("2026-06-21T07:30:00+02:00", "2026-06-21T06:30:00+02:00", "2026-06-21T07:30:00+02:00", .nap),
    ("2026-06-21T19:12:00+02:00", "2026-06-21T18:10:00+02:00", "2026-06-21T19:10:00+02:00", .night),
  ])
  func startValuesRoundNowDownTo5MinutesAndStart1HourBefore(
    now: String, fellAsleep: String, wokeUp: String, kind: SleepKind
  ) {
    let values = SleepStartValues.today(now: date(now), in: amsterdam)
    #expect(values.fellAsleep == date(fellAsleep))
    #expect(values.wokeUp == date(wokeUp))
    #expect(values.kind == kind)
  }

  @Test("On the current week, a new sleep starts from now")
  func onTheCurrentWeekANewSleepStartsFromNow() {
    let week = Week.current(now: now, in: amsterdam)
    #expect(SleepStartValues.forWeek(week, now: now, in: amsterdam) == SleepStartValues.today(now: now, in: amsterdam))
  }

  @Test("On another week, a new sleep starts inside its Sunday sleep day")
  func onAnotherWeekANewSleepStartsOnSunday() {
    let week = Week.current(now: now, in: amsterdam).adding(weeks: -1)
    #expect(
      SleepStartValues.forWeek(week, now: now, in: amsterdam)
        == SleepStartValues.on(week.sunday, now: now, in: amsterdam))
  }

  @Test func onAnEarlierSundayAt2010TheSleepIsOnTheEveningBefore() {
    let values = SleepStartValues.on(
      SleepDay(named: day(2026, 11, 8)), now: date("2026-11-15T20:10:00+01:00"), in: amsterdam)
    #expect(values.fellAsleep == date("2026-11-07T19:10:00+01:00"))
    #expect(values.wokeUp == date("2026-11-07T20:10:00+01:00"))
    #expect(values.kind == .night)
  }

  @Test func at1830TheSleepEndsAtTheEndOfTheSleepDay() {
    let values = SleepStartValues.on(
      SleepDay(named: day(2026, 11, 8)), now: date("2026-11-15T18:30:00+01:00"), in: amsterdam)
    #expect(values.fellAsleep == date("2026-11-08T17:00:00+01:00"))
    #expect(values.wokeUp == date("2026-11-08T18:00:00+01:00"))
    #expect(values.kind == .nap)
  }

  @Test func inTheMorningTheSleepIsOnTheNamedDateRoundedDownTo5Minutes() {
    let values = SleepStartValues.on(
      SleepDay(named: day(2026, 11, 1)), now: date("2026-11-11T10:03:00+01:00"), in: amsterdam)
    #expect(values.fellAsleep == date("2026-11-01T09:00:00+01:00"))
    #expect(values.wokeUp == date("2026-11-01T10:00:00+01:00"))
    #expect(values.kind == .nap)
  }

  @Test func at1900TheSleepIsOnTheEveningBefore() {
    let values = SleepStartValues.on(
      SleepDay(named: day(2026, 11, 8)), now: date("2026-11-15T19:00:00+01:00"), in: amsterdam)
    #expect(values.fellAsleep == date("2026-11-07T18:00:00+01:00"))
    #expect(values.wokeUp == date("2026-11-07T19:00:00+01:00"))
  }
}
