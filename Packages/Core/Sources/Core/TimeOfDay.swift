import Foundation

/// A time on the clock, from 00:00 to 23:59:59.
public struct TimeOfDay: Hashable, Sendable, CustomStringConvertible {
  /// Seconds after midnight, from 0 to less than 24 hours.
  public let seconds: TimeInterval

  public init(hour: Int, minute: Int, second: Double = 0) {
    self.init(seconds: TimeInterval(hour * 3600 + minute * 60) + second)
  }

  init(seconds: TimeInterval) {
    let day: TimeInterval = 24 * 3600
    self.seconds = seconds.truncatingRemainder(dividingBy: day) + (seconds < 0 ? day : 0)
  }

  /// The clock time of `instant` in `timeZone`.
  init(_ instant: Date, in timeZone: TimeZone) {
    let parts = Calendar.gregorian(in: timeZone).dateComponents([.hour, .minute, .second, .nanosecond], from: instant)
    self.init(
      hour: parts.hour ?? 0, minute: parts.minute ?? 0,
      second: Double(parts.second ?? 0) + Double(parts.nanosecond ?? 0) / 1e9)
  }

  /// The nearest 5 minutes, half up: 19:47:30 becomes 19:50, and 23:57:30 becomes 00:00.
  public var roundedToFiveMinutes: TimeOfDay {
    TimeOfDay(seconds: (seconds / 300 + 0.5).rounded(.down) * 300)
  }

  /// "06:55". Seconds are dropped.
  public var description: String {
    let minutes = Int(seconds / 60)
    return "\(twoDigits(minutes / 60)):\(twoDigits(minutes % 60))"
  }
}
