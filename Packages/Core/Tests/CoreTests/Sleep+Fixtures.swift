import Foundation

@testable import Core

/// The time zone of the tests: the app's time zone in the Netherlands.
let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!

/// The instant of an ISO 8601 date and time with a UTC offset, such as `2026-06-21T10:00:00+02:00`.
func date(_ iso: String) -> Date {
  let formatter = ISO8601DateFormatter()
  formatter.formatOptions = [.withInternetDateTime]
  return formatter.date(from: iso)!
}

/// A calendar date that exists.
func day(_ year: Int, _ month: Int, _ day: Int) -> CalendarDate {
  CalendarDate(year: year, month: month, day: day)!
}

/// An ended sleep of the child `childID`, from `start` to `end`, in ISO 8601.
func ended(_ start: String, _ end: String, _ kind: SleepKind = .nap, childID: UUID) -> Sleep {
  Sleep(id: UUID(), childID: childID, start: date(start), end: date(end), kind: kind)
}

/// The sleeps of `seed` of each child index in `childIDs`, with that child's id. The other children's sleeps drop.
func seedSleeps(_ seed: Seed, childIDs: [Int: UUID]) -> [Sleep] {
  seed.sleeps.compactMap { sleep in
    childIDs[sleep.childIndex].map {
      Sleep(id: UUID(), childID: $0, start: sleep.start, end: sleep.end, kind: sleep.kind)
    }
  }
}

/// A sleep of the child that has not ended.
func runningSleep(_ start: String, _ kind: SleepKind = .nap, childID: UUID) -> Sleep {
  Sleep(id: UUID(), childID: childID, start: date(start), end: nil, kind: kind)
}

/// The sleep day of Tuesday 3 November 2026, in the week of the `week` seed.
let tuesday3November = SleepDay(named: day(2026, 11, 3))

/// The sleep day of Wednesday 4 November 2026, in the week of the `week` seed.
let wednesday4November = SleepDay(named: day(2026, 11, 4))

/// The calendar date of Sunday 21 June 2026, the day of `now`.
let today = day(2026, 6, 21)

/// The default instant of a test: Sunday 21 June 2026, 10:00 in Amsterdam.
let now = date("2026-06-21T10:00:00+02:00")

/// Sunday 8 November 2026, 19:30: the week of Mon 2 – Sun 8 Nov has ended.
let sundayEvening = "2026-11-08T19:30:00+01:00"

/// The UTC time zone, for a rule that must not depend on the Netherlands.
let utc = TimeZone(identifier: "UTC")!

/// The path of the app, the first launch argument.
let executable = "/path/to/NapTime"

/// The id of the one child of a test.
let child = UUID()

/// The id of Mila, the first of two children.
let mila = UUID()

/// The id of Noah, the second of two children.
let noah = UUID()

/// Mila's birthdate: 1 year old in November 2026, so 11–14 h.
let milasBirthDate = day(2025, 3, 12)

/// Mila as a child of the family, born on `milasBirthDate`.
let milaChild = Child(id: UUID(), name: "Mila", birthDate: milasBirthDate, photo: nil)
