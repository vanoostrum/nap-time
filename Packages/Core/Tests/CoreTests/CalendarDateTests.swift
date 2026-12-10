import Foundation
import Testing

@testable import Core

@Suite struct CalendarDateTests {
  @Test func refusesDatesThatDoNotExist() {
    #expect(CalendarDate(year: 2025, month: 2, day: 29) == nil)
    #expect(CalendarDate(year: 2024, month: 2, day: 29) != nil)
    #expect(CalendarDate(year: 2025, month: 4, day: 31) == nil)
    #expect(CalendarDate(year: 2025, month: 13, day: 1) == nil)
    #expect(CalendarDate(year: 2025, month: 1, day: 0) == nil)
  }

  @Test func showsTheDayTheMonthAndTheYear() {
    #expect(day(2025, 3, 12).description == "12 March 2025")
    #expect(day(2022, 2, 10).description == "10 February 2022")
  }

  @Test func ordersByDate() {
    #expect(day(2025, 3, 12) < day(2025, 3, 13))
    #expect(day(2024, 12, 31) < day(2025, 1, 1))
  }

  @Test func addsDaysOverMonthsAndYears() {
    #expect(day(2025, 2, 28).adding(days: 1) == day(2025, 3, 1))
    #expect(day(2024, 2, 28).adding(days: 1) == day(2024, 2, 29))
    #expect(day(2025, 12, 31).adding(days: 1) == day(2026, 1, 1))
    #expect(day(2026, 1, 1).adding(days: -1) == day(2025, 12, 31))
  }

  @Test func subtractingYearsFromTheLeapDayGivesTheLastDayOfFebruary() {
    #expect(day(2028, 2, 29).subtracting(years: 7) == day(2021, 2, 28))
    #expect(day(2026, 6, 21).subtracting(years: 7) == day(2019, 6, 21))
  }

  @Test func readsTheCalendarDateOfAnInstantInTheTimeZone() {
    // 2026-06-20T23:30:00Z is already 21 June in Amsterdam.
    let instant = Date(timeIntervalSince1970: 1_781_998_200)
    #expect(CalendarDate(instant, in: amsterdam) == day(2026, 6, 21))
    #expect(CalendarDate(day(2025, 3, 12).date(in: amsterdam), in: amsterdam) == day(2025, 3, 12))
  }

  /// 02:30 on 28 March 2027 is in the hour that the change to summer time skips: it moves to the end of the gap.
  @Test func aTimeInTheSkippedHourMovesToTheEndOfTheGap() {
    let afterNoon: TimeInterval = 14 * 3600 + 30 * 60
    #expect(day(2027, 3, 27).instant(afterNoon: afterNoon, in: amsterdam) == date("2027-03-28T03:00:00+02:00"))
  }

  /// 02:30 on 31 October 2027 happens twice: the first one counts.
  @Test func aTimeInTheRepeatedHourTakesTheFirstOne() {
    let afterNoon: TimeInterval = 14 * 3600 + 30 * 60
    #expect(day(2027, 10, 30).instant(afterNoon: afterNoon, in: amsterdam) == date("2027-10-31T02:30:00+02:00"))
  }
}
