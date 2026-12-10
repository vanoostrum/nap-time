import Core
import Foundation
import Testing

@Suite struct FamilySharingTests {
  private func share(
    ownedByMe: Bool = true, owner: String? = "Alex", participants: [ShareFacts.Participant] = []
  ) -> ShareFacts.Share {
    ShareFacts.Share(isOwnedByMe: ownedByMe, ownerGivenName: owner, participants: participants)
  }

  @Test func noICloudAccountGivesNoICloud() {
    let facts = ShareFacts(
      hasICloudAccount: false, share: share(participants: [.init(accepted: true, givenName: "Sam")]))
    #expect(FamilySharing(facts) == .noICloud)
  }

  @Test func noShareGivesNotShared() {
    #expect(FamilySharing(ShareFacts(hasICloudAccount: true, share: nil)) == .notShared)
  }

  @Test func aShareWithOnlyTheOwnerGivesNotShared() {
    #expect(FamilySharing(ShareFacts(hasICloudAccount: true, share: share())) == .notShared)
  }

  @Test func onlyPendingParticipantsGiveInvited() {
    let facts = ShareFacts(
      hasICloudAccount: true, share: share(participants: [.init(accepted: false, givenName: "Sam")]))
    #expect(FamilySharing(facts) == .invited)
  }

  @Test func anAcceptedParticipantGivesSharedWithTheGivenName() {
    let facts = ShareFacts(
      hasICloudAccount: true,
      share: share(participants: [.init(accepted: false, givenName: "Kim"), .init(accepted: true, givenName: "Sam")]))
    #expect(FamilySharing(facts) == .shared(partner: "Sam"))
  }

  @Test func anAcceptedParticipantWithoutAGivenNameIsYourPartner() {
    let facts = ShareFacts(hasICloudAccount: true, share: share(participants: [.init(accepted: true, givenName: nil)]))
    #expect(FamilySharing(facts) == .shared(partner: "your partner"))
  }

  @Test func aShareOwnedBySomeoneElseGivesJoined() {
    let facts = ShareFacts(hasICloudAccount: true, share: share(ownedByMe: false, owner: "Alex"))
    #expect(FamilySharing(facts) == .joined(owner: "Alex"))
    let noName = ShareFacts(hasICloudAccount: true, share: share(ownedByMe: false, owner: nil))
    #expect(FamilySharing(noName) == .joined(owner: "your partner"))
  }

  @Test(
    arguments: [
      (FamilySharing.notShared, "Not shared yet", "Your partner sees and logs the same children and sleeps.", .invite),
      (.invited, "Invite sent", "Waiting for your partner to open the link.", .manage),
      (.shared(partner: "Sam"), "Shared with Sam", "You both see and log the same children and sleeps.", .manage),
      (
        .joined(owner: "Alex"), "Shared with you by Alex", "You both see and log the same children and sleeps.", .manage
      ),
      (.noICloud, "Not shared yet", "Sign in to iCloud in the iPhone Settings to share with your partner.", nil),
    ] as [(FamilySharing, String, String, SettingsShareButton?)])
  func eachSharingStateHasItsSettingsTitleTextAndButton(
    sharing: FamilySharing, title: String, text: String, button: SettingsShareButton?
  ) {
    #expect(sharing.settingsTitle == title)
    #expect(sharing.settingsText == text)
    #expect(sharing.settingsButton == button)
  }

  @Test func theSettingsButtonsHaveTheirTitles() {
    #expect(SettingsShareButton.invite.title == "Invite your partner")
    #expect(SettingsShareButton.manage.title == "Manage sharing")
  }

  @Test func aSharedTitleWithoutAPartnerNameSaysYourPartner() {
    #expect(FamilySharing.shared(partner: "your partner").settingsTitle == "Shared with your partner")
    #expect(FamilySharing.joined(owner: "your partner").settingsTitle == "Shared with you by your partner")
  }
}
