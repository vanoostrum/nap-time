import Foundation

/// How this phone shares the family (ADR 0005).
public enum FamilySharing: Hashable, Sendable {
  /// No share, or a share with no participant but the owner, such as after a cancelled share sheet.
  case notShared
  /// This phone owns the share, and the partner has not opened the link yet.
  case invited
  /// This phone owns the share, and the partner joined.
  case shared(partner: String)
  /// This phone joined the family of the owner.
  case joined(owner: String)
  /// The phone has no available iCloud account.
  case noICloud

  /// The name that the texts use when a participant gives no given name.
  public static let unnamed = "your partner"

  /// The state that the facts of the shares and the iCloud account give.
  public init(_ facts: ShareFacts) {
    guard facts.hasICloudAccount else {
      self = .noICloud
      return
    }
    guard let share = facts.share else {
      self = .notShared
      return
    }
    guard share.isOwnedByMe else {
      self = .joined(owner: share.ownerGivenName ?? Self.unnamed)
      return
    }
    if let partner = share.participants.first(where: \.accepted) {
      self = .shared(partner: partner.givenName ?? Self.unnamed)
    } else if share.participants.isEmpty {
      self = .notShared
    } else {
      self = .invited
    }
  }

  /// The first line of the share card in Settings.
  public var settingsTitle: String {
    switch self {
    case .notShared, .noICloud: "Not shared yet"
    case .invited: "Invite sent"
    case .shared(let partner): "Shared with \(partner)"
    case .joined(let owner): "Shared with you by \(owner)"
    }
  }

  /// The second line of the share card in Settings.
  public var settingsText: String {
    switch self {
    case .notShared: "Your partner sees and logs the same children and sleeps."
    case .invited: "Waiting for your partner to open the link."
    case .shared, .joined: "You both see and log the same children and sleeps."
    case .noICloud: "Sign in to iCloud in the iPhone Settings to share with your partner."
    }
  }

  /// The button under the share card, or `nil` for none.
  public var settingsButton: SettingsShareButton? {
    switch self {
    case .notShared: .invite
    case .invited, .shared, .joined: .manage
    case .noICloud: nil
    }
  }

  /// The phone joined the family of someone else.
  public var isJoined: Bool {
    if case .joined = self { true } else { false }
  }
}

/// The button under the share card in Settings.
public enum SettingsShareButton: Hashable, Sendable {
  /// "Invite your partner": makes the family share and opens the iCloud sharing sheet.
  case invite
  /// "Manage sharing": opens the iCloud sharing sheet for the existing share.
  case manage

  public var title: String {
    switch self {
    case .invite: "Invite your partner"
    case .manage: "Manage sharing"
    }
  }

  /// The alert when the iCloud sharing sheet cannot open.
  public var failureTitle: String {
    switch self {
    case .invite: "Could not start the invite"
    case .manage: "Could not open sharing"
    }
  }

  public static let failureText = "Check your connection and try again."
}

/// The facts of the family share and the iCloud account, as CloudKit gives them.
public struct ShareFacts: Hashable, Sendable {
  public var hasICloudAccount: Bool
  /// The family share in either store, or `nil` for none.
  public var share: Share?

  public init(hasICloudAccount: Bool, share: Share?) {
    self.hasICloudAccount = hasICloudAccount
    self.share = share
  }

  public struct Share: Hashable, Sendable {
    /// This phone's iCloud account owns the share.
    public var isOwnedByMe: Bool
    public var ownerGivenName: String?
    /// The participants other than the owner.
    public var participants: [Participant]

    public init(isOwnedByMe: Bool, ownerGivenName: String?, participants: [Participant]) {
      self.isOwnedByMe = isOwnedByMe
      self.ownerGivenName = ownerGivenName
      self.participants = participants
    }
  }

  public struct Participant: Hashable, Sendable {
    /// The participant opened the link and joined.
    public var accepted: Bool
    public var givenName: String?

    public init(accepted: Bool, givenName: String?) {
      self.accepted = accepted
      self.givenName = givenName
    }
  }
}

/// What the app does with an opened invite link.
public enum InviteRule {
  public enum Decision: Hashable, Sendable {
    /// The owner opened their own link: nothing happens.
    case ignore
    /// The phone is already in a family: the app shows the refusal alert.
    case refuse
    /// The app joins the family.
    case accept
  }

  /// One family per phone: a phone that is `joined`, `shared`, or `invited` refuses another family's invite.
  public static func decision(isOwnLink: Bool, sharing: FamilySharing) -> Decision {
    if isOwnLink { return .ignore }
    switch sharing {
    case .joined, .shared, .invited: return .refuse
    case .notShared, .noICloud: return .accept
    }
  }

  public static let refusalTitle = "You are already in a family"
  public static let refusalText =
    "Nap Time holds one family per phone. Leave or stop sharing in Settings, under Manage sharing, first."

  /// The alert when the app cannot join the family.
  public static let failedJoinTitle = "Could not join the family"
  public static let failedJoinText = "Check your connection and try again."
}
