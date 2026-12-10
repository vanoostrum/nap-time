import Foundation

/// The time from 18:00 on one date to 18:00 on the next, named after the second date (ADR 0006).
public struct SleepDay: Hashable, Sendable {
  /// The date the sleep day ends on.
  public let name: CalendarDate

  public init(named name: CalendarDate) {
    self.name = name
  }

  /// The sleep day that holds `instant` in `timeZone`.
  public init(containing instant: Date, in timeZone: TimeZone) {
    let calendar = Calendar.gregorian(in: timeZone)
    let date = CalendarDate(instant, in: timeZone)
    name = calendar.component(.hour, from: instant) >= 18 ? date.adding(days: 1) : date
  }

  /// From 18:00 on the date before `name` to 18:00 on `name`: 23 or 25 hours on the day the clock changes.
  public func interval(in timeZone: TimeZone) -> DateInterval {
    DateInterval(start: Self.sixPM(on: name.adding(days: -1), in: timeZone), end: Self.sixPM(on: name, in: timeZone))
  }

  private static func sixPM(on date: CalendarDate, in timeZone: TimeZone) -> Date {
    let parts = DateComponents(year: date.year, month: date.month, day: date.day, hour: 18)
    return Calendar.gregorian(in: timeZone).date(from: parts) ?? Date(timeIntervalSince1970: 0)
  }

  /// The sleeps that start in this sleep day, oldest first. A sleep belongs to the sleep day that holds its start,
  /// also when it crosses 18:00 (ADR 0006). A sleep that starts at exactly 18:00 belongs to the later day.
  public func sleeps(startingIn sleeps: [Sleep], in timeZone: TimeZone) -> [Sleep] {
    let interval = interval(in: timeZone)
    return
      sleeps
      .filter { interval.start <= $0.start && $0.start < interval.end }
      .sorted { $0.start < $1.start }
  }

  /// True from 18:00 on the named date. A day with a running sleep stays "so far" after that (`isDone`).
  public func hasEnded(now: Date, in timeZone: TimeZone) -> Bool {
    interval(in: timeZone).end <= now
  }

  /// True when 18:00 on the named date has passed and none of `sleepsOfTheDay` runs.
  func isDone(with sleepsOfTheDay: [Sleep], now: Date, in timeZone: TimeZone) -> Bool {
    hasEnded(now: now, in: timeZone) && !sleepsOfTheDay.contains(where: \.isRunning)
  }

  /// The full time asleep of the sleeps that start in this sleep day. A running sleep counts until `now`.
  func asleep(startingIn sleeps: [Sleep], now: Date, in timeZone: TimeZone) -> TimeInterval {
    Self.fullDuration(of: self.sleeps(startingIn: sleeps, in: timeZone), now: now)
  }

  /// The sum of the full durations of `sleeps`. A running sleep counts until `now`.
  static func fullDuration(of sleeps: [Sleep], now: Date) -> TimeInterval {
    sleeps.reduce(0) { $0 + max(0, ($1.end ?? now).timeIntervalSince($1.start)) }
  }

  /// "Mon".
  public var shortDayName: String { name.shortWeekdayName }

  /// "Monday 2 Nov".
  var longTitle: String { "\(name.weekdayName) \(name.day) \(name.shortMonth)" }
}

/// The total of "slept today" on the home screen.
public enum SleptToday {
  /// The sleep in the sleep day named after today's date: before 18:00 the current sleep day,
  /// from 18:00 to midnight the sleep day that just ended. Each sleep that starts in that sleep day
  /// counts whole, and a running sleep counts until `now`.
  public static func total(of sleeps: [Sleep], now: Date, in timeZone: TimeZone) -> TimeInterval {
    let today = CalendarDate(now, in: timeZone)
    return SleepDay(named: today).asleep(startingIn: sleeps, now: now, in: timeZone)
  }
}
