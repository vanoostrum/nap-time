import Foundation
import Testing

@testable import Core

@Suite struct JoinedTextTests {
  @Test func theJoinedTextNamesTheSharedChildren() {
    #expect(JoinedText.text(names: ["Mila"]) == "You now see and log Mila, together with your partner.")
    #expect(
      JoinedText.text(names: ["Mila", "Noah"]) == "You now see and log Mila and Noah, together with your partner.")
    #expect(
      JoinedText.text(names: ["Mila", "Noah", "Lou"])
        == "You now see and log Mila, Noah, and Lou, together with your partner.")
    #expect(JoinedText.title == "You joined the family")
  }
}
