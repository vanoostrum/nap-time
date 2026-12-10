/// The join screen that shows before the home screen and before "Add your child".
public enum JoinScreen: Hashable, Sendable {
  /// "Joining the family…".
  case joining
  /// "You joined the family".
  case joined

  /// `acceptRunning`: the app is accepting a share. `pendingJoin`: the app accepted a share and the partner has not
  /// tapped "Start" yet. `sharedChildCount`: the children in the shared store; a child only on this phone does not
  /// count. Gives `nil` for no join screen.
  public init?(acceptRunning: Bool, pendingJoin: Bool, sharedChildCount: Int) {
    if acceptRunning {
      self = .joining
    } else if !pendingJoin {
      return nil
    } else {
      self = sharedChildCount == 0 ? .joining : .joined
    }
  }

  public var title: String {
    switch self {
    case .joining: "Joining the family…"
    case .joined: JoinedText.title
    }
  }

  public static let joiningText = "This takes a few seconds."
}

/// The texts of "You joined the family".
public enum JoinedText {
  public static let title = "You joined the family"

  /// "You now see and log Mila and Noah, together with your partner.", with the names in the order they were added.
  public static func text(names: [String]) -> String {
    "You now see and log \(list(names)), together with your partner."
  }

  /// "Mila", "Mila and Noah", "Mila, Noah, and Lou".
  private static func list(_ names: [String]) -> String {
    switch names.count {
    case 0: ""
    case 1: names[0]
    case 2: "\(names[0]) and \(names[1])"
    default: "\(names.dropLast().joined(separator: ", ")), and \(names[names.count - 1])"
    }
  }
}
