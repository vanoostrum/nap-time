import Core
import XCTest

/// Adds, selects, edits, and deletes children through the screens, in test mode.
final class ChildFlowTests: XCTestCase {
  override func setUp() {
    continueAfterFailure = false
  }

  /// With no child, a name of only spaces does not enable "Add child".
  @MainActor
  func testANameOfOnlySpacesIsRefused() throws {
    let driver = AppDriver.launch(seed: .none)
    driver.typeName("   ")
    XCTAssertFalse(driver.button("Add child").isEnabled)
    driver.setBirthDate(day: 12, month: "March", year: 2025)
    XCTAssertFalse(driver.button("Add child").isEnabled, "A name of only spaces is refused")
  }

  /// With no child, "Add your child" adds the first child, and home shows that child.
  @MainActor
  func testAddingTheFirstChildOpensHomeWithThatChild() throws {
    let driver = AppDriver.launch(seed: .none)
    driver.typeName("Lou")
    driver.setBirthDate(day: 12, month: "March", year: 2025)
    driver.button("Add Lou").tap()
    driver.waitFor(driver.text("Lou is awake"))
    XCTAssertEqual(driver.avatars.count, 1, "The first child is added")
  }

  /// "+" adds a second child and selects it.
  @MainActor
  func testPlusAddsAndSelectsASecondChild() throws {
    let driver = AppDriver.launch(seed: .longName)
    driver.waitFor(driver.text("Maximiliana Rosalind Pepperpot is awake"))
    driver.button("Add a child").tap()
    driver.typeName("Noa")
    driver.setBirthDate(day: 5, month: "January", year: 2026)
    driver.button("Add Noa").tap()
    driver.waitFor(driver.text("Noa is awake"))
    XCTAssertEqual(driver.avatars.count, 2)
  }

  /// Tapping an avatar selects that child.
  @MainActor
  func testTappingAnAvatarSelectsThatChild() throws {
    let driver = AppDriver.launch(seed: .family)
    driver.waitFor(driver.text("Mila is awake"))
    driver.select(child: "Noah")
    XCTAssertFalse(driver.text("Mila is awake").exists)
  }

  /// Cancel on "Add a child" adds no child.
  @MainActor
  func testCancelOnAddAChildAddsNoChild() throws {
    let driver = AppDriver.launch(seed: .family)
    driver.waitFor(driver.text("Mila is awake"))
    driver.button("Add a child").tap()
    driver.waitFor(driver.text("Add a child"))
    driver.button("cancel").tap()
    driver.waitFor(driver.text("Mila is awake"))
    XCTAssertEqual(driver.avatars.count, 2, "Cancel adds no child")
  }

  /// Cancel in Edit child drops the changes.
  @MainActor
  func testCancelInEditChildDropsTheChanges() throws {
    let driver = AppDriver.launch(seed: .family)
    driver.openEdit("Mila")
    driver.replaceName(with: "Mia")
    driver.button("cancel").tap()
    driver.waitFor(driver.text("Mila is awake"))
    XCTAssertFalse(driver.text("Mia is awake").exists, "Cancel drops the changes")
  }

  /// Save in Edit child keeps the changes.
  @MainActor
  func testSaveInEditChildKeepsTheChanges() throws {
    let driver = AppDriver.launch(seed: .family)
    driver.openEdit("Mila")
    driver.replaceName(with: "Mia")
    driver.button("Save").tap()
    driver.waitFor(driver.text("Mia is awake"))
  }

  /// Cancel on the delete confirmation keeps the child.
  @MainActor
  func testCancelOnTheDeleteConfirmationKeepsTheChild() throws {
    let driver = AppDriver.launch(seed: .family)
    driver.openEdit("Mila")
    driver.button("Delete Mila").tap()
    driver.waitFor(driver.text("Delete Mila?"))
    driver.button("confirm-cancel").tap()
    XCTAssertTrue(driver.text("Delete Mila?").disappears(within: 10))
    driver.button("cancel").tap()
    driver.waitFor(driver.text("Mila is awake"))
    XCTAssertEqual(driver.avatars.count, 2, "Cancel on the confirmation keeps the child")
  }

  /// Mila is selected. Deleting her selects Noah, the first remaining child.
  @MainActor
  func testDeletingTheSelectedChildSelectsTheFirstRemainingChild() throws {
    let driver = AppDriver.launch(seed: .family)
    driver.openEdit("Mila")
    driver.button("Delete Mila").tap()
    driver.confirmDelete()
    driver.waitFor(driver.text("Noah is awake"))
    XCTAssertEqual(driver.avatars.count, 1)
  }

  /// Deleting the last child opens "Add your child".
  @MainActor
  func testDeletingTheLastChildOpensAddYourChild() throws {
    let driver = AppDriver.launch(seed: .longName)
    driver.openEdit("Maximiliana Rosalind Pepperpot")
    driver.button("Delete Maximiliana Rosalind Pepperpot").tap()
    driver.confirmDelete()
    driver.waitFor(driver.text("Add your child"))
  }
}
