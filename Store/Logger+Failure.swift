import Foundation
import OSLog

extension Logger {
  /// Logs a failure with its message, and the type and the code of the error, in public. The description of the
  /// error stays private, because a Core Data or CloudKit error can name a child or a participant.
  public func failure(_ message: String, error: any Error) {
    self.error(
      """
      \(message, privacy: .public): \(String(reflecting: type(of: error)), privacy: .public) \
      \((error as NSError).code, privacy: .public): \(String(describing: error), privacy: .private)
      """)
  }
}
