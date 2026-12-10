import Foundation

/// The texts of the delete confirmations.
public enum DeleteText {
  /// "This deletes Mila and all of Mila's sleeps, on both phones. You cannot undo this.", or "…, on this phone. …"
  /// for a child only on this phone.
  public static func child(name: String, onlyOnThisPhone: Bool) -> String {
    "This deletes \(name) and all of \(name)'s sleeps, \(place(onlyOnThisPhone)). You cannot undo this."
  }

  /// "This deletes Mila's night from 19:45 to 06:55, on both phones. You cannot undo this.", or "…, on this phone. …"
  /// for a sleep of a child only on this phone. A running sleep ends at `now`.
  public static func sleep(
    _ sleep: Sleep, name: String, onlyOnThisPhone: Bool, now: Date, in timeZone: TimeZone
  ) -> String {
    let range = "\(ClockTime.text(sleep.start, in: timeZone)) to \(ClockTime.text(sleep.end ?? now, in: timeZone))"
    return
      "This deletes \(name)'s \(sleep.kind.rawValue) from \(range), \(place(onlyOnThisPhone)). You cannot undo this."
  }

  private static func place(_ onlyOnThisPhone: Bool) -> String {
    onlyOnThisPhone ? "on this phone" : "on both phones"
  }
}
