/// A child's age on a date.
public struct Age: Equatable, Sendable {
  /// Whole days since birth.
  public let days: Int
  /// Whole months since birth. A child reaches a month on the same day of the month,
  /// or on the last day of a shorter month.
  public let months: Int

  public var weeks: Int { days / 7 }
  public var years: Int { months / 12 }

  public init(of birthDate: CalendarDate, on today: CalendarDate) {
    guard birthDate < today else {
      days = 0
      months = 0
      return
    }
    days = today.dayNumber - birthDate.dayNumber
    var months = (today.year - birthDate.year) * 12 + (today.month - birthDate.month)
    if today.day < min(birthDate.day, CalendarDate.daysIn(year: today.year, month: today.month)) {
      months -= 1
    }
    self.months = months
  }

  /// "Mila is 3 days old": days under 1 week, weeks under 1 month, months under 1 year, then years.
  public func sentence(name: String) -> String {
    "\(name) is \(text) old"
  }

  /// "3 days", "1 week", "5 months", or "1 year": days under 1 week, weeks under 1 month,
  /// months under 1 year, then years.
  public var text: String {
    let count: Int
    let unit: String
    if days < 7 {
      (count, unit) = (days, "day")
    } else if months < 1 {
      (count, unit) = (weeks, "week")
    } else if months < 12 {
      (count, unit) = (months, "month")
    } else {
      (count, unit) = (years, "year")
    }
    return "\(count) \(unit)\(count == 1 ? "" : "s")"
  }
}

/// The dates that the birthdate picker allows: a child from 0 to 6 years old.
public enum BirthDateLimits {
  /// From the day after the date 7 years ago, to today.
  public static func forAdding(today: CalendarDate) -> ClosedRange<CalendarDate> {
    today.subtracting(years: 7).adding(days: 1)...today
  }

  /// Like `forAdding`, but the earliest date is the saved birthdate when that is earlier,
  /// so a child who turned 7 keeps the saved birthdate.
  public static func forEditing(saved: CalendarDate, today: CalendarDate) -> ClosedRange<CalendarDate> {
    let adding = forAdding(today: today)
    return min(saved, adding.lowerBound)...adding.upperBound
  }

  /// The date the wheel opens on: the chosen birthdate, or today, kept inside `limits`.
  public static func wheelStart(chosen: CalendarDate?, today: CalendarDate, limits: ClosedRange<CalendarDate>)
    -> CalendarDate
  {
    min(max(chosen ?? today, limits.lowerBound), limits.upperBound)
  }
}

/// The hint under the birthdate: the age and the recommended range.
public enum ChildHint {
  /// "Mila is 1 year old. The range is 11–14 h of sleep a day."
  public static func text(name: String, birthDate: CalendarDate, today: CalendarDate) -> String {
    let age = Age(of: birthDate, on: today).sentence(name: name)
    let range = RecommendedRange(birthDate: birthDate, on: today)
    return "\(age). The range is \(range) of sleep a day."
  }
}
