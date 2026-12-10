import Core
import XCTest

/// A user action whose write fails (`--fail-writes`) shows what failed, and the screen keeps its state (CRAFT-221).
final class FailureAlertFlowTests: XCTestCase {
  private let sleepingNow = "2026-06-21T23:30:00+02:00"
  private let longName = "Maximiliana Rosalind Pepperpot"

  override func setUp() {
    continueAfterFailure = false
  }

  @MainActor
  func testAFailedWakeUpShowsOneAlertAndTheSleepStillRuns() throws {
    let driver = AppDriver.launch(seed: .sleeping, now: sleepingNow, failsWrites: true)
    driver.waitFor(driver.button("Wake up"))
    // Two taps within 500 ms: the second tap is ignored, so one alert shows.
    driver.button("Wake up").doubleTap()
    driver.closeAlert("Nap Time could not save this", message: "Mila is still sleeping. Try again.")
    XCTAssertTrue(driver.text("Mila is sleeping").exists)
    XCTAssertTrue(driver.text("3 h 48 m · since 19:42").exists)
    XCTAssertTrue(driver.button("Wake up").exists)
    // A new tap tries again, and fails again.
    driver.button("Wake up").tap()
    driver.closeAlert("Nap Time could not save this", message: "Mila is still sleeping. Try again.")
    XCTAssertTrue(driver.text("Mila is sleeping").exists)
  }

  @MainActor
  func testAFailedSleepTimeShowsTheAlertAndTheChildStaysAwake() throws {
    let driver = AppDriver.launch(seed: .evening, now: sleepingNow, failsWrites: true)
    driver.waitFor(driver.button("Sleep time"))
    driver.button("Sleep time").tap()
    driver.closeAlert("Nap Time could not save this", message: "Mila is still awake. Try again.")
    XCTAssertTrue(driver.text("Mila is awake").exists)
    XCTAssertTrue(driver.button("Sleep time").exists)
  }

  @MainActor
  func testAFailedNapTimeShowsTheAlertAndTheChildStaysAwake() throws {
    let driver = AppDriver.launch(seed: .family, failsWrites: true)
    driver.waitFor(driver.button("Nap time"))
    driver.button("Nap time").tap()
    driver.closeAlert("Nap Time could not save this", message: "Mila is still awake. Try again.")
    XCTAssertTrue(driver.text("Mila is awake").exists)
    XCTAssertTrue(driver.button("Nap time").exists)
  }

  @MainActor
  func testAFailedDeleteFromHomeKeepsEditChildAndCanBeTriedAgain() throws {
    let driver = AppDriver.launch(seed: .family, failsWrites: true)
    driver.openEdit("Mila")
    for _ in 0..<2 {
      driver.app.buttons["delete"].tap()
      driver.confirmDeleteChild()
      driver.closeAlert("Nap Time could not delete Mila", message: "Mila is still in your family. Try again.")
      XCTAssertTrue(driver.text("Edit child").exists)
      XCTAssertFalse(driver.app.buttons["confirm-delete"].exists)
    }
    driver.app.buttons["cancel"].tap()
    driver.waitFor(driver.app.descendants(matching: .any)["home"])
    XCTAssertEqual(driver.avatars.count, 2)
  }

  @MainActor
  func testAFailedDeleteOfTheLastChildFromSettingsKeepsSettingsOpen() throws {
    let driver = AppDriver.launch(seed: .longName, failsWrites: true)
    driver.openSettings()
    driver.openChildRow(longName)
    driver.app.buttons["delete"].tap()
    driver.confirmDeleteChild()
    driver.closeAlert(
      "Nap Time could not delete \(longName)", message: "\(longName) is still in your family. Try again.")
    XCTAssertTrue(driver.text("Edit child").exists)
    driver.app.buttons["cancel"].tap()
    driver.waitFor(driver.app.descendants(matching: .any)["settings"])
    XCTAssertEqual(driver.childRows, [longName])
    XCTAssertFalse(driver.text("Add your child").exists)
  }

  @MainActor
  func testAFailedSaveOrDeleteOfASleepKeepsTheFormWithTheRedText() throws {
    let driver = AppDriver.launch(seed: .family, failsWrites: true)
    driver.tapSleepLink("Add a sleep from earlier")
    driver.button("Add sleep").tap()
    driver.waitFor(driver.text("Nap Time could not save this. Try again."))
    XCTAssertTrue(driver.app.descendants(matching: .any)["sleep-form"].exists)
    driver.app.buttons["cancel"].tap()
    driver.waitForFormToClose()

    driver.tapStatusLine("since 06:55 · 11 h 10 m slept today")
    driver.button("Delete this sleep").tap()
    let confirm = driver.app.buttons["confirm-delete"]
    driver.waitFor(confirm)
    confirm.tap()
    driver.waitFor(driver.text("Nap Time could not delete this. Try again."))
    XCTAssertTrue(driver.app.descendants(matching: .any)["sleep-form"].exists)
  }
}
