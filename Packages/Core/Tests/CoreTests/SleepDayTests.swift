import Foundation
import Testing

@testable import Core

@Suite struct SleepDayTests {
  private let utc = TimeZone(identifier: "UTC")!
  private let tuesday = SleepDay(named: day(2026, 11, 3))

  @Test func aSleepDayIsNamedAfterTheDateItEndsOn() {
    #expect(SleepDay(containing: date("2026-06-21T17:59:59+02:00"), in: amsterdam).name == day(2026, 6, 21))
    #expect(SleepDay(containing: date("2026-06-21T18:00:00+02:00"), in: amsterdam).name == day(2026, 6, 22))
    #expect(SleepDay(containing: date("2026-06-21T00:30:00+02:00"), in: amsterdam).name == day(2026, 6, 21))
  }

  @Test func oneInstantFallsInADifferentSleepDayPerTimeZone() {
    let instant = date("2026-06-21T17:30:00Z")
    #expect(SleepDay(containing: instant, in: amsterdam).name == day(2026, 6, 22))
    #expect(SleepDay(containing: instant, in: utc).name == day(2026, 6, 21))
    #expect(ClockTime.text(instant, in: amsterdam) == "19:30")
    #expect(ClockTime.text(instant, in: utc) == "17:30")
  }

  @Test func aSleepDayRunsFrom18To18AndIs23Or25HoursAtAClockChange() {
    let june = SleepDay(named: day(2026, 6, 21)).interval(in: amsterdam)
    #expect(june.start == date("2026-06-20T18:00:00+02:00"))
    #expect(june.end == date("2026-06-21T18:00:00+02:00"))
    // Summer time starts on Sunday 29 March 2026, winter time on Sunday 25 October 2026.
    #expect(SleepDay(named: day(2026, 3, 29)).interval(in: amsterdam).duration == 23 * 3600)
    #expect(SleepDay(named: day(2026, 10, 25)).interval(in: amsterdam).duration == 25 * 3600)
  }

  @Test("Each sleep day of a week has the short name of its weekday, Monday first")
  func eachSleepDayHasAShortDayName() {
    let week = Week(containing: tuesday)
    #expect(week.days.map(\.shortDayName) == ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
  }
}
