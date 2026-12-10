import Core
import XCTest

/// Starts the app in test mode and drives the child screens.
@MainActor
struct AppDriver {
  let app = XCUIApplication()

  /// Starts the app with `--test-mode --seed <seed>`, and `--now <now>` when given, else the default test time.
  /// Appends `--fail-writes` when `failsWrites` is true.
  @discardableResult
  static func launch(seed: Seed, now: String? = nil, failsWrites: Bool = false) -> AppDriver {
    let driver = AppDriver()
    driver.app.launchArguments =
      [LaunchArguments.testMode, LaunchArguments.seed, seed.rawValue]
      + (now.map { [LaunchArguments.now, $0] } ?? [])
      + (failsWrites ? [LaunchArguments.failWrites] : [])
    driver.app.launch()
    return driver
  }

  /// The sky behind the home screen. Its value is the raw value of a `SkyPhase`.
  private var sky: XCUIElement { app.descendants(matching: .any)["sky"] }

  /// Waits until the sky has this value, and fails the test when it does not.
  func waitForSky(_ phase: SkyPhase, file: StaticString = #filePath, line: UInt = #line) {
    let value = phase.rawValue
    waitFor(sky, file: file, line: line)
    if (sky.value as? String) == value { return }
    let matches = NSPredicate(format: "value == %@", value)
    let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: matches, object: sky)], timeout: 10)
    XCTAssertEqual(result, .completed, "The sky is \(sky.value ?? "nil"), not \(value)", file: file, line: line)
  }

  /// An element with this label: a text, or a button whose label is that text, such as the status line.
  func text(_ label: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
  }

  func button(_ label: String) -> XCUIElement { app.buttons[label] }

  var avatars: XCUIElementQuery { app.descendants(matching: .any).matching(identifier: "avatar") }

  /// Waits for an element and fails the test when it does not show.
  func waitFor(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(element.appears(within: 30), "Not found: \(element)", file: file, line: line)
  }

  /// Types into the name field and closes the keyboard.
  func typeName(_ name: String) {
    let field = app.textFields["name"]
    waitFor(field)
    field.tap()
    field.typeText(name + "\n")
  }

  /// Replaces the text in the name field and closes the keyboard.
  func replaceName(with name: String) {
    let field = app.textFields["name"]
    waitFor(field)
    field.tap()
    let old = (field.value as? String) ?? ""
    field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2) + name + "\n")
  }

  /// Opens the birthdate sheet, sets the wheels, and taps Done.
  func setBirthDate(day: Int, month: String, year: Int) {
    button("birthdate").tap()
    let wheels = app.pickerWheels
    waitFor(wheels.firstMatch)
    XCTAssertEqual(wheels.count, 3)
    // Find each wheel by its value, since the order depends on the locale.
    var yearWheel: XCUIElement?
    var monthWheel: XCUIElement?
    var dayWheel: XCUIElement?
    for index in 0..<wheels.count {
      let wheel = wheels.element(boundBy: index)
      let value = (wheel.value as? String) ?? ""
      if let number = Int(value) {
        if number > 31 { yearWheel = wheel } else { dayWheel = wheel }
      } else {
        monthWheel = wheel
      }
    }
    yearWheel?.adjust(toPickerWheelValue: String(year))
    monthWheel?.adjust(toPickerWheelValue: month)
    dayWheel?.adjust(toPickerWheelValue: String(day))
    button("Done").tap()
    XCTAssertTrue(wheels.firstMatch.disappears(within: 10))
  }

  /// Taps a child's avatar, and waits until the home screen shows that child awake.
  func select(child name: String, file: StaticString = #filePath, line: UInt = #line) {
    button(name).tap()
    waitFor(text(ChildStatus.heading(name: name, isSleeping: false)), file: file, line: line)
  }

  /// Touches and holds a child's avatar, which opens Edit child.
  func openEdit(_ name: String) {
    let avatar = button(name)
    waitFor(avatar)
    avatar.press(forDuration: 1.2)
    // A busy CI simulator sometimes drops the synthesized press (seen in CRAFT-43 and CRAFT-44 runs),
    // so press once more. The test still fails when Edit child does not open.
    if !text("Edit child").appears(within: 10) {
      avatar.press(forDuration: 1.2)
    }
    waitFor(text("Edit child"))
  }

  /// Taps the red button of a delete confirmation, after it shows and can take a tap.
  /// Every UI test that confirms a delete, of a child or a sleep, uses this: a tap before the confirmation shows fails
  /// on a busy simulator.
  func confirmDelete(file: StaticString = #filePath, line: UInt = #line) {
    let confirm = app.buttons["confirm-delete"]
    waitFor(confirm, file: file, line: line)
    if confirm.isHittable {
      confirm.tap()
      return
    }
    let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: confirm)
    XCTAssertEqual(
      XCTWaiter().wait(for: [hittable], timeout: 10), .completed, "confirm-delete cannot take a tap", file: file,
      line: line)
    confirm.tap()
  }

  /// Taps the home screen's status line, which opens the running sleep or the last sleep.
  func tapStatusLine(_ line: String) {
    let status = app.buttons["status-line"]
    waitFor(status)
    XCTAssertEqual(status.label, line)
    status.tap()
    waitFor(sleepForm)
  }

  /// Taps "Add a sleep from earlier" or "Woke earlier? Set the time" below the main button.
  func tapSleepLink(_ label: String) {
    let link = button(label)
    waitFor(link)
    link.tap()
    waitFor(sleepForm)
  }

  /// Waits until the sleep form has closed.
  func waitForFormToClose(file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(
      sleepForm.disappears(within: 10), "The sleep form is still open",
      file: file,
      line: line)
  }

  /// Taps the Charts tab and waits for the Charts screen.
  func openCharts() {
    let tab = button("Charts")
    waitFor(tab)
    tab.tap()
    waitFor(app.descendants(matching: .any)["charts"])
  }

  /// Taps the Today tab and waits for the home screen.
  func openToday() {
    let tab = button("Today")
    waitFor(tab)
    tab.tap()
    waitFor(app.descendants(matching: .any)["home"])
  }

  /// The bars of "Hours per day", Monday first. Each label is "<weekday> <day> <month>, <duration>".
  var bars: XCUIElementQuery { app.descendants(matching: .any).matching(identifier: "bar") }

  /// The value of each bar: "in range", "too little", "too much", or "so far".
  var barValues: [String] {
    (0..<bars.count).map { (bars.element(boundBy: $0).value as? String) ?? "" }
  }

  /// The rows of the timeline "When <name> slept", Monday first. Each label is "<weekday> <day> <month> details".
  var rows: XCUIElementQuery { app.descendants(matching: .any).matching(identifier: "row") }

  /// The open day sheet.
  var daySheet: XCUIElement { app.descendants(matching: .any)["day-sheet"] }

  /// The open sleep form: Add a sleep, Edit sleep, or the running sleep's form.
  var sleepForm: XCUIElement { app.descendants(matching: .any)["sleep-form"] }

  /// Taps a timeline row, such as "Tuesday 3 Nov details", and waits for the day sheet with that day's title.
  func openDaySheet(row label: String, title: String, file: StaticString = #filePath, line: UInt = #line) {
    let row = rows.matching(NSPredicate(format: "label == %@", label)).firstMatch
    waitFor(row, file: file, line: line)
    row.tap()
    waitFor(daySheet, file: file, line: line)
    waitFor(text(title), file: file, line: line)
  }

  /// Taps a bar of "Hours per day", Monday first, and waits for the day sheet with that day's title.
  func openDaySheet(bar index: Int, title: String, file: StaticString = #filePath, line: UInt = #line) {
    let bar = bars.element(boundBy: index)
    waitFor(bar, file: file, line: line)
    bar.tap()
    waitFor(daySheet, file: file, line: line)
    waitFor(text(title), file: file, line: line)
  }

  /// Waits until the day sheet has closed.
  func waitForDaySheetToClose(file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(daySheet.disappears(within: 10), "The day sheet is still open", file: file, line: line)
  }

  /// Taps the dimmed charts above the day sheet.
  func tapDimmedCharts() {
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
  }

  /// The "What to try" card at the end of the Charts screen.
  var whatToTry: XCUIElement { app.descendants(matching: .any)["what-to-try"] }

  /// The tip or "keep logging" text on the "What to try" card. Its label ends with the bold part.
  var tip: XCUIElement { app.descendants(matching: .any)["tip"] }

  /// Scrolls the Charts screen to its end, so the whole "What to try" card shows.
  func scrollToWhatToTry(file: StaticString = #filePath, line: UInt = #line) {
    waitFor(whatToTry, file: file, line: line)
    let scrollView = app.scrollViews.firstMatch
    for _ in 0..<3 {
      scrollView.swipeUp()
    }
    XCTAssertTrue(whatToTry.isHittable, "The What to try card does not show", file: file, line: line)
  }

  /// Scrolls the Charts screen back to its top, where the timeline rows show.
  func scrollChartsToTop() {
    let scrollView = app.scrollViews.firstMatch
    for _ in 0..<3 {
      scrollView.swipeDown()
    }
  }

  /// Taps the gear on the home screen and waits for Settings.
  func openSettings() {
    let gear = button("Settings")
    waitFor(gear)
    gear.tap()
    waitFor(app.descendants(matching: .any)["settings"])
  }

  /// The child rows in Settings.
  private var childRowElements: XCUIElementQuery {
    app.descendants(matching: .any).matching(identifier: "child-row")
  }

  /// The child rows in Settings, by name, top first.
  var childRows: [String] {
    (0..<childRowElements.count).map { childRowElements.element(boundBy: $0).label }
  }

  /// The second line of each child row in Settings, top first, such as "1 year · 11–14 h", with
  /// ", Only on this phone" for a child only on this phone.
  var childRowValues: [String] {
    (0..<childRowElements.count).map { (childRowElements.element(boundBy: $0).value as? String) ?? "" }
  }

  /// Taps a child's row in Settings and waits for Edit child.
  func openChildRow(_ name: String) {
    let row = childRowElements.matching(NSPredicate(format: "label == %@", name)).firstMatch
    waitFor(row)
    row.tap()
    waitFor(text("Edit child"))
  }

  /// Waits for an alert with this title, and fails the test when it does not show.
  func waitForAlert(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
    waitFor(app.alerts[title], file: file, line: line)
  }

  /// Checks that the one alert on screen has this title, this message, and one button "OK", then taps OK and waits
  /// until the alert has closed.
  func closeAlert(_ title: String, message: String, file: StaticString = #filePath, line: UInt = #line) {
    waitForAlert(title, file: file, line: line)
    let alert = app.alerts[title]
    XCTAssertEqual(app.alerts.count, 1, "More than one alert", file: file, line: line)
    XCTAssertTrue(alert.staticTexts[message].exists, "Not found: \(message)", file: file, line: line)
    XCTAssertEqual(alert.buttons.count, 1, file: file, line: line)
    alert.buttons["OK"].tap()
    XCTAssertTrue(alert.disappears(within: 10), "The alert is still open", file: file, line: line)
  }

  /// Saves a screenshot of the app as `<entry point>.png`.
  func attachScreenshot(_ entryPoint: String, to testCase: XCTestCase) {
    testCase.attachEntryPoint(entryPoint, png: app.screenshot().pngRepresentation)
  }
}

@MainActor
extension XCUIElement {
  /// True when the element shows within the timeout. Checks at once first: `waitForExistence`
  /// checks only after one second, even when the element is already there, and the UI tests wait often.
  fileprivate func appears(within timeout: TimeInterval) -> Bool {
    exists || waitForExistence(timeout: timeout)
  }

  /// True when the element is gone within the timeout. Checks at once first, as `appears(within:)` does.
  func disappears(within timeout: TimeInterval) -> Bool {
    !exists || waitForNonExistence(timeout: timeout)
  }
}
