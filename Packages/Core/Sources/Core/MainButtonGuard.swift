/// Ignores a fast second tap on the main button of the home screen. "Wake up" replaces "Nap time" or "Sleep time"
/// in the same place, so a fast second tap would end the sleep that the first tap just started.
public struct MainButtonGuard: Sendable {
  /// The shortest time between two taps that both count.
  public static let interval: Duration = .milliseconds(500)

  private var lastAccepted: ContinuousClock.Instant?

  public init() {}

  /// True for the first tap, and for a tap at least `interval` after the last tap that counted. An ignored tap does
  /// not move the last tap that counted.
  public mutating func accepts(at instant: ContinuousClock.Instant) -> Bool {
    if let lastAccepted, lastAccepted.duration(to: instant) < Self.interval { return false }
    lastAccepted = instant
    return true
  }
}
