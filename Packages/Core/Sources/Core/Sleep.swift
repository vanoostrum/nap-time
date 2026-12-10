import Foundation

/// One period in which a child sleeps. A running sleep has no end yet.
public struct Sleep: Identifiable, Hashable, Sendable {
  public let id: UUID
  public let childID: UUID
  public var start: Date
  /// `nil` while the sleep runs.
  public var end: Date?
  public var kind: SleepKind

  public init(id: UUID, childID: UUID, start: Date, end: Date?, kind: SleepKind) {
    self.id = id
    self.childID = childID
    self.start = start
    self.end = end
    self.kind = kind
  }

  public var isRunning: Bool { end == nil }

  /// A sleep shorter than this is not kept: "Wake up" deletes it.
  public static let shortest: TimeInterval = 60

  /// The order of sleeps that both phones agree on: the earliest start first, then the lowest id.
  static func startsFirst(_ a: Sleep, _ b: Sleep) -> Bool {
    a.start != b.start ? a.start < b.start : a.id.uuidString < b.id.uuidString
  }
}

/// A night or a nap.
public enum SleepKind: String, CaseIterable, Codable, Sendable {
  case night
  case nap

  /// A sleep that starts from 18:00 to 05:59 in `timeZone` is a night. Any other sleep is a nap.
  public static func guess(start: Date, in timeZone: TimeZone) -> SleepKind {
    let hour = Calendar.gregorian(in: timeZone).component(.hour, from: start)
    return hour >= 18 || hour < 6 ? .night : .nap
  }

  /// The main button's text while the child is awake: what a tap starts.
  public var startTitle: String {
    switch self {
    case .night: "Sleep time"
    case .nap: "Nap time"
    }
  }
}
