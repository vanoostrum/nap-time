import Foundation
import Testing

@testable import Core

@Suite struct WeekTests {
  @Test func sundayAt1759IsInTheWeekThatEndsThatSundayAnd1800IsInTheNextWeek() {
    let before = Week.current(now: date("2026-11-08T17:59:00+01:00"), in: amsterdam)
    let after = Week.current(now: date("2026-11-08T18:00:00+01:00"), in: amsterdam)
    #expect(before.monday == day(2026, 11, 2))
    #expect(after.monday == day(2026, 11, 9))
    #expect(after == before.adding(weeks: 1))
  }

  @Test func onSundayEveningTheChartsOpenOnTheWeekThatJustEnded() {
    let now = date("2026-11-08T19:00:00+01:00")
    #expect(Week.opening(now: now, in: amsterdam).monday == day(2026, 11, 2))
    #expect(Week.current(now: now, in: amsterdam).monday == day(2026, 11, 9))
  }

  @Test func aWeekHasSevenSleepDaysFromMondayToSunday() {
    let week = Week(containing: SleepDay(named: day(2026, 11, 5)))
    #expect(week.days.map(\.name) == (2...8).map { day(2026, 11, $0) })
    #expect(week.sunday.name == day(2026, 11, 8))
  }

  @Test(arguments: [
    ((2026, 11, 2), "Mon 2 – Sun 8 Nov"),
    ((2026, 11, 30), "Mon 30 Nov – Sun 6 Dec"),
    ((2026, 12, 28), "Mon 28 Dec – Sun 3 Jan"),
  ])
  func theTitleNamesTheFirstAndTheLastDay(monday: (Int, Int, Int), title: String) {
    #expect(Week(containing: SleepDay(named: day(monday.0, monday.1, monday.2))).title == title)
  }

  @Test func theArrowsRunFromTheWeekOfTheFirstSleepToTheCurrentWeek() {
    let weeks = Week.reachable(
      firstSleepStart: date("2026-06-20T19:45:00+02:00"), now: date("2026-11-11T10:00:00+01:00"), in: amsterdam)
    #expect(weeks.lowerBound.monday == day(2026, 6, 15))
    #expect(weeks.upperBound.monday == day(2026, 11, 9))
  }

  @Test func aChildWithNoSleepsHasOneWeekOnAWeekday() {
    let weeks = Week.reachable(firstSleepStart: nil, now: date("2026-11-11T10:00:00+01:00"), in: amsterdam)
    #expect(weeks.lowerBound == weeks.upperBound)
    #expect(weeks.lowerBound.monday == day(2026, 11, 9))
  }

  @Test func aChildWithNoSleepsOnSundayAt1900CanGoToTheCurrentWeekButNotBack() {
    let now = date("2026-11-08T19:00:00+01:00")
    let weeks = Week.reachable(firstSleepStart: nil, now: now, in: amsterdam)
    let opening = Week.opening(now: now, in: amsterdam)
    #expect(opening.monday == day(2026, 11, 2))
    #expect(weeks.lowerBound == opening)
    #expect(weeks.upperBound == opening.adding(weeks: 1))
  }

  @Test func aFirstSleepOnSundayAfter1800RunsFromTheWeekThatEndedToTheCurrentWeek() {
    let now = date("2026-11-08T19:00:00+01:00")
    let weeks = Week.reachable(firstSleepStart: date("2026-11-08T18:45:00+01:00"), now: now, in: amsterdam)
    #expect(weeks.lowerBound.monday == day(2026, 11, 2))
    #expect(weeks.upperBound.monday == day(2026, 11, 9))
  }
}
