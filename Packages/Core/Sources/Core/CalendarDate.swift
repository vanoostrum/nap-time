import Foundation

/// A calendar date: a year, a month, and a day in the Gregorian calendar, with no time and no time zone. A birthdate,
/// the name of a sleep day, and today's date are calendar dates.
///
/// It is not an instant, so a child's age does not move with the time zone.
public struct CalendarDate: Hashable, Comparable, Sendable, CustomStringConvertible {
  public let year: Int
  public let month: Int
  public let day: Int

  /// `nil` when the date does not exist, such as 29 February 2025.
  public init?(year: Int, month: Int, day: Int) {
    guard (1...12).contains(month), (1...Self.daysIn(year: year, month: month)).contains(day) else { return nil }
    self.year = year
    self.month = month
    self.day = day
  }

  /// The calendar date of an instant in `timeZone`.
  public init(_ instant: Date, in timeZone: TimeZone) {
    let parts = Calendar.gregorian(in: timeZone).dateComponents([.year, .month, .day], from: instant)
    self.init(dayNumber: Self.dayNumber(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1))
  }

  /// The start of this date in `timeZone`.
  public func date(in timeZone: TimeZone) -> Date {
    let parts = DateComponents(year: year, month: month, day: day)
    return Calendar.gregorian(in: timeZone).date(from: parts) ?? Date(timeIntervalSince1970: 0)
  }

  /// The instant `afterNoon` of wall-clock time after 12:00 on this date, in `timeZone`. A time in the gap of the
  /// change to summer time moves to the end of the gap, and a time in the repeated hour takes its first occurrence.
  func instant(afterNoon: TimeInterval, in timeZone: TimeZone) -> Date {
    let day: TimeInterval = 24 * 3600
    let total = 12 * 3600 + afterNoon
    let midnight = adding(days: Int(total / day)).date(in: timeZone)
    let minutes = Int(total.truncatingRemainder(dividingBy: day) / 60)
    let parts = DateComponents(hour: minutes / 60, minute: minutes % 60, second: 0)
    return Calendar.gregorian(in: timeZone).nextDate(
      after: midnight.addingTimeInterval(-1), matching: parts, matchingPolicy: .nextTime, repeatedTimePolicy: .first,
      direction: .forward) ?? midnight
  }

  /// "12 March 2025".
  public var description: String {
    "\(day) \(Self.monthNames[month - 1]) \(year)"
  }

  public static func < (lhs: CalendarDate, rhs: CalendarDate) -> Bool {
    (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
  }

  public func adding(days: Int) -> CalendarDate {
    CalendarDate(dayNumber: dayNumber + days)
  }

  /// The same day `years` earlier, or the last day of the month when that day does not exist.
  public func subtracting(years: Int) -> CalendarDate {
    let year = self.year - years
    return CalendarDate(uncheckedYear: year, month: month, day: min(day, Self.daysIn(year: year, month: month)))
  }

  /// Days since 1 January 1970.
  var dayNumber: Int { Self.dayNumber(year: year, month: month, day: day) }

  static func daysIn(year: Int, month: Int) -> Int {
    switch month {
    case 2: isLeap(year) ? 29 : 28
    case 4, 6, 9, 11: 30
    default: 31
    }
  }

  private static func isLeap(_ year: Int) -> Bool {
    (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
  }

  private init(uncheckedYear year: Int, month: Int, day: Int) {
    self.year = year
    self.month = month
    self.day = day
  }

  // The day-number conversions follow Howard Hinnant's days_from_civil and civil_from_days.

  private static func dayNumber(year: Int, month: Int, day: Int) -> Int {
    let y = month <= 2 ? year - 1 : year
    let era = (y >= 0 ? y : y - 399) / 400
    let yearOfEra = y - era * 400
    let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
    let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
    return era * 146_097 + dayOfEra - 719_468
  }

  private init(dayNumber: Int) {
    let z = dayNumber + 719_468
    let era = (z >= 0 ? z : z - 146_096) / 146_097
    let dayOfEra = z - era * 146_097
    let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
    let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
    let mp = (5 * dayOfYear + 2) / 153
    let day = dayOfYear - (153 * mp + 2) / 5 + 1
    let month = mp < 10 ? mp + 3 : mp - 9
    self.init(uncheckedYear: yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month: month, day: day)
  }

  private static let monthNames = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
  ]
}
