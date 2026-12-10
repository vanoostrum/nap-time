import Foundation

/// A duration as the app shows it.
public enum SleepDuration {
  /// "45 m" under 1 hour, else "2 h 14 m" or "12 h 05 m". Seconds are dropped.
  public static func text(_ duration: TimeInterval) -> String {
    let minutes = max(0, Int(duration / 60))
    guard minutes >= 60 else { return "\(minutes) m" }
    return "\(minutes / 60) h \(twoDigits(minutes % 60)) m"
  }
}

/// A time of day as the app shows it.
public enum ClockTime {
  /// "06:55": 24-hour time in `timeZone`.
  public static func text(_ instant: Date, in timeZone: TimeZone) -> String {
    let parts = Calendar.gregorian(in: timeZone).dateComponents([.hour, .minute], from: instant)
    return "\(twoDigits(parts.hour ?? 0)):\(twoDigits(parts.minute ?? 0))"
  }
}

func twoDigits(_ value: Int) -> String {
  value < 10 ? "0\(value)" : "\(value)"
}
