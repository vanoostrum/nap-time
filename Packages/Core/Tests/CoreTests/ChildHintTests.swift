import Core
import Foundation
import Testing

@Suite struct ChildHintTests {
  @Test func hintGivesTheAgeAndTheRange() {
    #expect(
      ChildHint.text(name: "Mila", birthDate: day(2025, 3, 12), today: day(2026, 6, 21))
        == "Mila is 1 year old. The range is 11–14 h of sleep a day.")
    #expect(
      ChildHint.text(name: "Noah", birthDate: day(2022, 2, 10), today: day(2026, 6, 21))
        == "Noah is 4 years old. The range is 10–13 h of sleep a day.")
  }
}
