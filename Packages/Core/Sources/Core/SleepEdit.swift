import Foundation

/// Why the sleep form cannot save a sleep. The cases are in the order the form checks them.
public enum SleepProblem: Hashable, Sendable {
  /// The wake-up is less than `Sleep.shortest` after the start, or before it.
  case tooShort
  /// The start or the wake-up is after now.
  case inTheFuture
  /// The sleep is longer than `SleepSaveRule.longest`.
  case tooLong
  /// The sleep overlaps this other sleep of the same child.
  case overlaps(Sleep)

  /// The red reason line under "Woke up".
  public func text(childName: String, in timeZone: TimeZone) -> String {
    switch self {
    case .tooShort:
      return "Wake-up must be at least 1 minute after falling asleep."
    case .inTheFuture:
      return "This time is in the future."
    case .tooLong:
      return "A sleep can't be longer than 24 hours."
    case .overlaps(let other):
      let from = "This overlaps \(childName)'s \(other.kind.rawValue) from \(ClockTime.text(other.start, in: timeZone))"
      guard let end = other.end else { return "\(from), still asleep." }
      return "\(from) to \(ClockTime.text(end, in: timeZone))."
    }
  }
}

/// The rule that says whether the sleep form, and `FamilyStore.saveSleep`, can save a sleep.
public enum SleepSaveRule {
  /// The longest sleep that the form saves. "Wake up" keeps a longer one.
  public static let longest: TimeInterval = 24 * 3600

  /// The first problem of `sleep`, or `nil` when it can be saved.
  ///
  /// `others` are the saved sleeps; only those of the same child, other than `sleep` itself, count.
  /// A running sleep counts until `now`. For a running `sleep`, only the future rule and the overlap apply.
  public static func problem(of sleep: Sleep, among others: [Sleep], now: Date) -> SleepProblem? {
    if let end = sleep.end {
      let duration = end.timeIntervalSince(sleep.start)
      if duration < Sleep.shortest { return .tooShort }
      if sleep.start > now || end > now { return .inTheFuture }
      if duration > longest { return .tooLong }
    } else if sleep.start > now {
      return .inTheFuture
    }
    let end = sleep.end ?? now
    let overlapping = others.first { other in
      other.childID == sleep.childID && other.id != sleep.id && other.start < end && sleep.start < (other.end ?? now)
    }
    return overlapping.map(SleepProblem.overlaps)
  }
}

/// The values that "Add a sleep from earlier" starts with.
public struct SleepStartValues: Hashable, Sendable {
  public let fellAsleep: Date
  public let wokeUp: Date
  /// The night-or-nap guess from `fellAsleep`.
  public let kind: SleepKind

  public init(fellAsleep: Date, wokeUp: Date, kind: SleepKind) {
    self.fellAsleep = fellAsleep
    self.wokeUp = wokeUp
    self.kind = kind
  }

  /// For the current sleep day: "Woke up" at `now` rounded down to 5 minutes, "Fell asleep" 1 hour before.
  public static func today(now: Date, in timeZone: TimeZone) -> SleepStartValues {
    let calendar = Calendar.gregorian(in: timeZone)
    let parts = calendar.dateComponents([.minute, .second, .nanosecond], from: now)
    let extra = TimeInterval((parts.minute ?? 0) % 5 * 60 + (parts.second ?? 0)) + Double(parts.nanosecond ?? 0) / 1e9
    let wokeUp = now.addingTimeInterval(-extra)
    let fellAsleep = wokeUp.addingTimeInterval(-3600)
    return SleepStartValues(
      fellAsleep: fellAsleep, wokeUp: wokeUp, kind: SleepKind.guess(start: fellAsleep, in: timeZone))
  }

  /// For another sleep day, so the whole sleep lies inside `sleepDay`: "Woke up" at the clock time of `now`
  /// rounded down to 5 minutes, on the evening before from 19:00 to 23:59 and on the named date otherwise,
  /// and "Fell asleep" 1 hour before. When "Woke up" would pass 18:00 on the named date, it is 17:00 to 18:00.
  public static func on(_ sleepDay: SleepDay, now: Date, in timeZone: TimeZone) -> SleepStartValues {
    let calendar = Calendar.gregorian(in: timeZone)
    let clock = calendar.dateComponents([.hour, .minute], from: now)
    let hour = clock.hour ?? 0
    let date = hour >= 19 ? sleepDay.name.adding(days: -1) : sleepDay.name
    let parts = DateComponents(
      year: date.year, month: date.month, day: date.day, hour: hour, minute: (clock.minute ?? 0) / 5 * 5)
    let end = sleepDay.interval(in: timeZone).end
    let wokeUp = min(calendar.date(from: parts) ?? end, end)
    let fellAsleep = wokeUp.addingTimeInterval(-3600)
    return SleepStartValues(
      fellAsleep: fellAsleep, wokeUp: wokeUp, kind: SleepKind.guess(start: fellAsleep, in: timeZone))
  }
}

/// A time on the sleep form.
public enum SleepFormTime {
  private static let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
  private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

  /// "Sun 21 Jun · 09:00", in `timeZone`.
  public static func text(_ instant: Date, in timeZone: TimeZone) -> String {
    let parts = Calendar.gregorian(in: timeZone).dateComponents([.weekday, .day, .month], from: instant)
    let weekday = weekdays[((parts.weekday ?? 1) - 1) % 7]
    let month = months[((parts.month ?? 1) - 1) % 12]
    return "\(weekday) \(parts.day ?? 1) \(month) · \(ClockTime.text(instant, in: timeZone))"
  }
}

extension SleepFormTime {
  /// The time a picker opens on: `value`, kept between `earliest` and `now`.
  public static func pickerStart(_ value: Date, earliest: Date, now: Date) -> Date {
    min(max(value, earliest), now)
  }
}

extension SleepStartValues {
  /// "Add a sleep" on the Charts screen: from now on the current week, else inside the week's Sunday sleep day.
  public static func forWeek(_ week: Week, now: Date, in timeZone: TimeZone) -> SleepStartValues {
    week == Week.current(now: now, in: timeZone)
      ? today(now: now, in: timeZone) : on(week.sunday, now: now, in: timeZone)
  }
}

/// Which sleep form to show, with its one input.
public enum SleepFormMode: Hashable, Sendable {
  /// "Add a sleep", with the start values that the caller gives.
  case new(SleepStartValues, childID: Child.ID)
  /// "Edit sleep" for a sleep that has ended, with "Delete this sleep".
  case edit(Sleep)
  /// "Woke earlier?" for the running sleep: saving ends it.
  case wokeEarlier(Sleep)
  /// "Edit sleep" for the running sleep: saving keeps it running.
  case runningStart(Sleep)

  public var childID: Child.ID {
    switch self {
    case .new(_, let childID): childID
    case .edit(let sleep), .wokeEarlier(let sleep), .runningStart(let sleep): sleep.childID
    }
  }

  /// A tap on the status line: the running sleep, else the last sleep, else nothing.
  public static func statusLine(childSleeps: [Sleep]) -> SleepFormMode? {
    if let running = childSleeps.first(where: \.isRunning) { return .runningStart(running) }
    return childSleeps.max { $0.start < $1.start }.map(SleepFormMode.edit)
  }

  /// "Woke earlier? Set the time" while a sleep runs, "Add a sleep from earlier" while the child is awake.
  public static func sleepLink(childID: Child.ID, childSleeps: [Sleep], now: Date, in timeZone: TimeZone)
    -> SleepFormMode
  {
    if let running = childSleeps.first(where: \.isRunning) { return .wokeEarlier(running) }
    return .new(SleepStartValues.today(now: now, in: timeZone), childID: childID)
  }

  /// A pencil on the day sheet, or the status line: a running sleep keeps running, an ended sleep can be deleted.
  public static func editing(_ sleep: Sleep) -> SleepFormMode {
    sleep.isRunning ? .runningStart(sleep) : .edit(sleep)
  }

  /// The values that the form opens with.
  public func startValues(now: Date, in timeZone: TimeZone) -> SleepFormValues {
    switch self {
    case .new(let values, _):
      return SleepFormValues(sleepID: nil, fellAsleep: values.fellAsleep, wokeUp: values.wokeUp, kind: nil)
    case .edit(let sleep):
      return SleepFormValues(sleepID: sleep.id, fellAsleep: sleep.start, wokeUp: sleep.end ?? now, kind: sleep.kind)
    case .wokeEarlier(let sleep):
      // The pickers are to the minute, so "Woke up" starts at now without its seconds.
      let minute = Calendar.gregorian(in: timeZone).dateInterval(of: .minute, for: now)?.start ?? now
      return SleepFormValues(sleepID: sleep.id, fellAsleep: sleep.start, wokeUp: minute, kind: sleep.kind)
    case .runningStart(let sleep):
      return SleepFormValues(sleepID: sleep.id, fellAsleep: sleep.start, wokeUp: nil, kind: sleep.kind)
    }
  }

  /// "1 h 00 m of sleep", "2 h 14 m of sleep. Mila is awake after you save.", or "2 h 36 m so far".
  /// A running sleep, with no `end`, counts until `now`.
  public func durationHint(start: Date, end: Date?, now: Date, name: String) -> String {
    let duration = SleepDuration.text((end ?? now).timeIntervalSince(start))
    switch self {
    case .new, .edit: return "\(duration) of sleep"
    case .wokeEarlier: return "\(duration) of sleep. \(name) is awake after you save."
    case .runningStart: return "\(duration) so far"
    }
  }
}

/// The values that the sleep form opens with.
public struct SleepFormValues: Hashable, Sendable {
  /// The id of the saved sleep, or `nil` for a new sleep, so the form makes its id.
  public let sleepID: Sleep.ID?
  public let fellAsleep: Date
  /// `nil` keeps the sleep running.
  public let wokeUp: Date?
  /// The saved type, or `nil` to follow the guess from "Fell asleep".
  public let kind: SleepKind?

  public init(sleepID: Sleep.ID?, fellAsleep: Date, wokeUp: Date?, kind: SleepKind?) {
    self.sleepID = sleepID
    self.fellAsleep = fellAsleep
    self.wokeUp = wokeUp
    self.kind = kind
  }
}
