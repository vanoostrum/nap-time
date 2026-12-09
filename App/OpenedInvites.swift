import CloudKit
import Observation

/// The invite that the partner opened, held until the family store has loaded and the app handles it.
///
/// `SceneDelegate` is created by the system, so it reaches the one instance through `shared`.
@MainActor @Observable
final class OpenedInvites {
  static let shared = OpenedInvites()

  var metadata: CKShare.Metadata?
}
