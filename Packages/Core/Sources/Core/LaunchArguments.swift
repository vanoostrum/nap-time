import Foundation

/// A launch argument with a value that the app cannot use.
public enum LaunchArgumentError: Error, Equatable, CustomStringConvertible {
  /// The argument, such as `--now`, has no value.
  case missingValue(argument: String)
  /// The value of `--now` is not an ISO 8601 date with a UTC offset.
  case badDate(String)
  /// The value of `--seed` names no seed.
  case unknownSeed(String)

  /// "Bad value for launch argument --now: 'tomorrow'", or "…: missing" for a missing value.
  public var description: String {
    switch self {
    case .missingValue(let argument): "Bad value for launch argument \(argument): missing"
    case .badDate(let value): "Bad value for launch argument \(LaunchArguments.now): '\(value)'"
    case .unknownSeed(let value): "Bad value for launch argument \(LaunchArguments.seed): '\(value)'"
    }
  }
}

/// Reads the app's launch arguments.
///
/// - `--test-mode` starts test mode.
/// - `--now <ISO 8601 date with a UTC offset>` replaces the fixed clock in test mode.
/// - `--seed <name>` picks the data that test mode starts with. The names are the raw values of `Seed`. The default is `none`.
/// - `--fail-writes` makes each write of the family store throw after the seed has loaded.
///
/// - `--init-cloudkit-schema` makes a Debug build fill the development CloudKit schema once (ADR 0011).
///   It does not change the `AppMode`, and test mode ignores it.
///
/// Without `--test-mode`, `--now`, `--seed`, and `--fail-writes` are ignored and not checked. Unknown arguments are ignored.
public enum LaunchArguments {
  public static let testMode = "--test-mode"
  public static let now = "--now"
  public static let seed = "--seed"
  public static let failWrites = "--fail-writes"
  public static let initCloudKitSchema = "--init-cloudkit-schema"

  /// `true` when the arguments hold `--init-cloudkit-schema` and not `--test-mode`.
  public static func initializesCloudKitSchema(_ arguments: [String]) -> Bool {
    arguments.contains(initCloudKitSchema) && !arguments.contains(testMode)
  }

  /// The mode that `arguments` give. Throws a `LaunchArgumentError` for a bad value in test mode.
  public static func parse(_ arguments: [String]) throws -> AppMode {
    guard arguments.contains(testMode) else { return .normal }

    var environment = TestEnvironment.standard
    if let raw = try value(of: now, in: arguments) {
      guard let date = parseDate(raw) else { throw LaunchArgumentError.badDate(raw) }
      environment.now = date
    }
    if let raw = try value(of: seed, in: arguments) {
      guard let value = Seed(rawValue: raw) else { throw LaunchArgumentError.unknownSeed(raw) }
      environment.seed = value
    }
    environment.failsWrites = arguments.contains(failWrites)
    return .test(environment)
  }

  private static func value(of argument: String, in arguments: [String]) throws(LaunchArgumentError) -> String? {
    guard let index = arguments.lastIndex(of: argument) else { return nil }
    let next = arguments.index(after: index)
    guard next < arguments.endIndex, !arguments[next].hasPrefix("--") else {
      throw .missingValue(argument: argument)
    }
    return arguments[next]
  }

  /// An ISO 8601 date and time that must hold a UTC offset, such as `2026-06-21T22:15:00+02:00` or `...Z`.
  private static func parseDate(_ raw: String) -> Date? {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    if let date = formatter.date(from: raw) { return date }
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: raw)
  }
}
