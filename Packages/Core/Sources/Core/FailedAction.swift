/// A user action on Home or in Settings that failed. The app shows its `title` and `message` in a system alert
/// with "OK" (`design/pages/home/error.html`).
public enum FailedAction: Hashable, Sendable {
  /// "Sleep time" or "Nap time", for the child with this name.
  case startSleep(name: String)
  /// "Wake up", for the child with this name.
  case wakeUp(name: String)
  /// "Delete <name>" on Edit child.
  case deleteChild(name: String)
  /// "Invite your partner" or "Manage sharing": the iCloud sharing sheet did not open.
  case openSharing(SettingsShareButton)
  /// The sharing sheet did not save the share.
  case saveSharing
  /// "Remove me" on a phone that joined the family.
  case leaveFamily
  /// "Stop sharing" on the owner's phone.
  case stopSharing

  /// The failure of "Stop sharing" or "Remove me": leaving the family on a joined phone, else stopping sharing.
  public static func didStopSharing(sharing: FamilySharing) -> FailedAction {
    sharing.isJoined ? .leaveFamily : .stopSharing
  }

  public var title: String {
    switch self {
    case .startSleep, .wakeUp: "Nap Time could not save this"
    case .deleteChild(let name): "Nap Time could not delete \(name)"
    case .openSharing(let button): button.failureTitle
    case .saveSharing: "Could not save sharing"
    case .leaveFamily: "Could not leave the family"
    case .stopSharing: "Could not stop sharing"
    }
  }

  public var message: String {
    switch self {
    case .startSleep(let name): "\(name) is still awake. Try again."
    case .wakeUp(let name): "\(name) is still sleeping. Try again."
    case .deleteChild(let name): "\(name) is still in your family. Try again."
    case .openSharing, .saveSharing, .leaveFamily, .stopSharing: SettingsShareButton.failureText
    }
  }
}
