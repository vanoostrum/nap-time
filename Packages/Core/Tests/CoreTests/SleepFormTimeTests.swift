import Core
import Foundation
import Testing

@Suite struct SleepFormTimeTests {
  private let now = date("2026-06-21T10:00:00+02:00")

  @Test func aFormTimeShowsTheDayAndTheTime() {
    #expect(SleepFormTime.text(date("2026-06-20T19:45:00+02:00"), in: amsterdam) == "Sat 20 Jun · 19:45")
    #expect(SleepFormTime.text(date("2026-06-21T09:00:00+02:00"), in: amsterdam) == "Sun 21 Jun · 09:00")
    #expect(SleepFormTime.text(date("2026-11-02T20:54:00+01:00"), in: amsterdam) == "Mon 2 Nov · 20:54")
  }

  @Test("A picker opens on its value, kept between the birthdate and now")
  func aPickerOpensOnItsValueBetweenTheBirthdateAndNow() {
    let earliest = date("2025-03-12T00:00:00+01:00")
    let value = date("2026-06-21T09:00:00+02:00")
    #expect(SleepFormTime.pickerStart(value, earliest: earliest, now: now) == value)
    #expect(SleepFormTime.pickerStart(date("2025-03-11T23:00:00+01:00"), earliest: earliest, now: now) == earliest)
    #expect(SleepFormTime.pickerStart(date("2026-06-21T10:05:00+02:00"), earliest: earliest, now: now) == now)
  }
}
