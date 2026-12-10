import Foundation
import Testing

@testable import Core

@Suite struct SunTimesTests {
  /// The reference sun times of Utrecht in Europe/Amsterdam, from the spec.
  @Test(arguments: [
    (day(2026, 6, 21), "2026-06-21T05:19:00+02:00", "2026-06-21T22:04:00+02:00"),
    (day(2026, 11, 15), "2026-11-15T08:00:00+01:00", "2026-11-15T16:48:00+01:00"),
    (day(2026, 12, 21), "2026-12-21T08:46:00+01:00", "2026-12-21T16:29:00+01:00"),
    (day(2026, 3, 29), "2026-03-29T07:22:00+02:00", "2026-03-29T20:08:00+02:00"),
    (day(2026, 10, 25), "2026-10-25T07:22:00+01:00", "2026-10-25T17:24:00+01:00"),
  ])
  func sunTimesOfUtrechtAreWithinTwoMinutes(on: CalendarDate, sunrise: String, sunset: String) {
    let sun = SunTimes(on: on)
    #expect(abs(sun.sunrise.timeIntervalSince(date(sunrise))) <= 120)
    #expect(abs(sun.sunset.timeIntervalSince(date(sunset))) <= 120)
  }
}
