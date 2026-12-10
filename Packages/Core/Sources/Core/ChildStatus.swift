import Foundation

/// What the home screen shows for a child: asleep or awake, the sky, and the status line.
public struct ChildStatus: Equatable, Sendable {
  public let isSleeping: Bool
  public let sky: SkyPhase
  /// "2 h 14 m · since 19:42" while a sleep runs; else "since 06:55 · 11 h 10 m slept today",
  /// with "since" only when the last sleep ended in the past 24 hours.
  public let line: String

  /// `sleeps` are the sleeps of one child.
  public init(sleeps: [Sleep], now: Date, in timeZone: TimeZone) {
    sky = SkyPhase(at: now, in: timeZone)
    if let running = sleeps.first(where: \.isRunning) {
      isSleeping = true
      let duration = SleepDuration.text(now.timeIntervalSince(running.start))
      line = "\(duration) · since \(ClockTime.text(running.start, in: timeZone))"
      return
    }
    isSleeping = false
    let total = "\(SleepDuration.text(SleptToday.total(of: sleeps, now: now, in: timeZone))) slept today"
    if let lastEnd = sleeps.compactMap(\.end).max(), now.timeIntervalSince(lastEnd) < 24 * 3600 {
      line = "since \(ClockTime.text(lastEnd, in: timeZone)) · \(total)"
    } else {
      line = total
    }
  }

  /// "Mila is sleeping" or "Mila is awake".
  public static func heading(name: String, isSleeping: Bool) -> String {
    "\(name) is \(isSleeping ? "sleeping" : "awake")"
  }
}
