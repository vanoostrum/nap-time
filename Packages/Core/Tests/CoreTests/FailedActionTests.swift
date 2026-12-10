import Testing

@testable import Core

@Suite struct FailedActionTests {
  private let longName = "Maximiliana Rosalind Pepperpot"
  private let checkConnection = "Check your connection and try again."

  @Test("A failed \"Wake up\" says that the child is still sleeping")
  func aFailedWakeUpSaysTheChildIsStillSleeping() {
    #expect(FailedAction.wakeUp(name: "Mila").title == "Nap Time could not save this")
    #expect(FailedAction.wakeUp(name: "Mila").message == "Mila is still sleeping. Try again.")
  }

  @Test("A failed \"Sleep time\" or \"Nap time\" says that the child is still awake")
  func aFailedStartSaysTheChildIsStillAwake() {
    #expect(FailedAction.startSleep(name: "Mila").title == "Nap Time could not save this")
    #expect(FailedAction.startSleep(name: "Mila").message == "Mila is still awake. Try again.")
  }

  @Test("A failed delete names the child, who is still in the family")
  func aFailedDeleteNamesTheChild() {
    #expect(FailedAction.deleteChild(name: "Mila").title == "Nap Time could not delete Mila")
    #expect(FailedAction.deleteChild(name: "Mila").message == "Mila is still in your family. Try again.")
  }

  @Test("A long name shows in full in the title and the message")
  func aLongNameShowsInFull() {
    #expect(FailedAction.deleteChild(name: longName).title == "Nap Time could not delete \(longName)")
    #expect(FailedAction.deleteChild(name: longName).message == "\(longName) is still in your family. Try again.")
    #expect(FailedAction.wakeUp(name: longName).message == "\(longName) is still sleeping. Try again.")
    #expect(FailedAction.startSleep(name: longName).message == "\(longName) is still awake. Try again.")
  }

  @Test(
    "A sharing sheet that did not open keeps the copy of its button",
    arguments: [
      SettingsShareButton.invite, .manage,
    ])
  func aFailedOpenKeepsTheCopyOfItsButton(button: SettingsShareButton) {
    #expect(FailedAction.openSharing(button).title == button.failureTitle)
    #expect(FailedAction.openSharing(button).message == SettingsShareButton.failureText)
  }

  @Test("The failures of the sharing sheet ask to check the connection")
  func theSharingFailuresAskToCheckTheConnection() {
    #expect(FailedAction.saveSharing.title == "Could not save sharing")
    #expect(FailedAction.leaveFamily.title == "Could not leave the family")
    #expect(FailedAction.stopSharing.title == "Could not stop sharing")
    for action in [FailedAction.saveSharing, .leaveFamily, .stopSharing] {
      #expect(action.message == checkConnection)
    }
  }

  @Test("A failed stop is leaving the family on a joined phone, and stopping sharing on the owner's phone")
  func aFailedStopDependsOnWhoOwnsTheShare() {
    #expect(FailedAction.didStopSharing(sharing: .joined(owner: "Alex")) == .leaveFamily)
    #expect(FailedAction.didStopSharing(sharing: .invited) == .stopSharing)
    #expect(FailedAction.didStopSharing(sharing: .shared(partner: "Sam")) == .stopSharing)
  }
}
