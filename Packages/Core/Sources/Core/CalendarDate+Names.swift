extension CalendarDate {
  private static let weekdayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
  private static let monthNames = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
  ]

  /// "Monday".
  var weekdayName: String { Self.weekdayNames[weekdayFromMonday] }

  /// "Mon".
  var shortWeekdayName: String { String(weekdayName.prefix(3)) }

  /// "November".
  var monthName: String { Self.monthNames[month - 1] }

  /// "Nov".
  var shortMonth: String { String(monthName.prefix(3)) }
}
