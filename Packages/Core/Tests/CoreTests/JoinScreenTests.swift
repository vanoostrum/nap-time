import Core
import Foundation
import Testing

@Suite struct JoinScreenTests {
  @Test func noAcceptRunningAndNoPendingJoinGivesNoJoinScreen() {
    #expect(JoinScreen(acceptRunning: false, pendingJoin: false, sharedChildCount: 0) == nil)
    #expect(JoinScreen(acceptRunning: false, pendingJoin: false, sharedChildCount: 2) == nil)
  }

  @Test func acceptRunningGivesJoining() {
    #expect(JoinScreen(acceptRunning: true, pendingJoin: false, sharedChildCount: 0) == .joining)
    #expect(JoinScreen(acceptRunning: true, pendingJoin: true, sharedChildCount: 0) == .joining)
    #expect(JoinScreen(acceptRunning: true, pendingJoin: true, sharedChildCount: 2) == .joining)
  }

  @Test func aPendingJoinWithNoSharedChildGivesJoining() {
    // A child only on this phone is not in the shared store, so the count is 0.
    #expect(JoinScreen(acceptRunning: false, pendingJoin: true, sharedChildCount: 0) == .joining)
    #expect(JoinScreen.joining.title == "Joining the family…")
    #expect(JoinScreen.joiningText == "This takes a few seconds.")
  }

  @Test func aPendingJoinWithASharedChildGivesJoined() {
    #expect(JoinScreen(acceptRunning: false, pendingJoin: true, sharedChildCount: 1) == .joined)
    #expect(JoinScreen.joined.title == "You joined the family")
  }
}
