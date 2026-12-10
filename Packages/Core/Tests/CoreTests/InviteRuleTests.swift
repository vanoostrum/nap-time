import Core
import Foundation
import Testing

@Suite struct InviteRuleTests {
  @Test func theInviteRuleIgnoresTheOwnLink() {
    for sharing in [FamilySharing.notShared, .invited, .shared(partner: "Sam"), .noICloud] {
      #expect(InviteRule.decision(isOwnLink: true, sharing: sharing) == .ignore)
    }
  }

  @Test func theInviteRuleRefusesAPhoneInAFamily() {
    for sharing in [FamilySharing.joined(owner: "Alex"), .shared(partner: "Sam"), .invited] {
      #expect(InviteRule.decision(isOwnLink: false, sharing: sharing) == .refuse)
    }
    #expect(InviteRule.refusalTitle == "You are already in a family")
    #expect(
      InviteRule.refusalText
        == "Nap Time holds one family per phone. Leave or stop sharing in Settings, under Manage sharing, first.")
  }

  @Test func theInviteRuleAcceptsOtherwise() {
    #expect(InviteRule.decision(isOwnLink: false, sharing: .notShared) == .accept)
    #expect(InviteRule.decision(isOwnLink: false, sharing: .noICloud) == .accept)
  }
}
