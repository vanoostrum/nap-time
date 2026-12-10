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
