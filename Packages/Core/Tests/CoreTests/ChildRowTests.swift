import Core
import Foundation
import Testing

@Suite struct ChildRowTests {
  private let today = CalendarDate(year: 2026, month: 6, day: 21)!

  @Test func theRowTextGivesTheAgeAndTheRange() {
    #expect(ChildRow.text(birthDate: CalendarDate(year: 2025, month: 3, day: 12)!, today: today) == "1 year · 11–14 h")
    #expect(ChildRow.text(birthDate: CalendarDate(year: 2022, month: 2, day: 10)!, today: today) == "4 years · 10–13 h")
    #expect(ChildRow.text(birthDate: CalendarDate(year: 2024, month: 5, day: 3)!, today: today) == "2 years · 11–14 h")
    #expect(ChildRow.text(birthDate: CalendarDate(year: 2026, month: 6, day: 20)!, today: today) == "1 day · 14–17 h")
    #expect(ChildRow.text(birthDate: CalendarDate(year: 2026, month: 6, day: 16)!, today: today) == "5 days · 14–17 h")
    #expect(ChildRow.text(birthDate: CalendarDate(year: 2026, month: 6, day: 14)!, today: today) == "1 week · 14–17 h")
    #expect(ChildRow.text(birthDate: CalendarDate(year: 2026, month: 5, day: 21)!, today: today) == "1 month · 14–17 h")
    #expect(
      ChildRow.text(birthDate: CalendarDate(year: 2026, month: 1, day: 10)!, today: today) == "5 months · 12–16 h")
  }

  @Test func theRangeChangesOnTheBirthday() {
    // Lou turns 3 on 21 June 2026: the range moves from 11–14 h to 10–13 h on that day.
    #expect(ChildRow.text(birthDate: CalendarDate(year: 2023, month: 6, day: 22)!, today: today) == "2 years · 11–14 h")
    #expect(ChildRow.text(birthDate: CalendarDate(year: 2023, month: 6, day: 21)!, today: today) == "3 years · 10–13 h")
  }
}
