import Foundation
import Testing

@testable import Core

@Suite struct AgeTests {
  @Test(arguments: [
    (day(2026, 6, 21), "Mila is 0 days old"),
    (day(2026, 6, 20), "Mila is 1 day old"),
    (day(2026, 6, 15), "Mila is 6 days old"),
    (day(2026, 6, 14), "Mila is 1 week old"),
    (day(2026, 5, 22), "Mila is 4 weeks old"),
    (day(2026, 5, 21), "Mila is 1 month old"),
    (day(2025, 6, 22), "Mila is 11 months old"),
    (day(2025, 6, 21), "Mila is 1 year old"),
    (day(2025, 3, 12), "Mila is 1 year old"),
    (day(2022, 2, 10), "Mila is 4 years old"),
  ])
  func ageText(birthDate: CalendarDate, expected: String) {
    #expect(Age(of: birthDate, on: day(2026, 6, 21)).sentence(name: "Mila") == expected)
  }

  @Test func reachesAMonthOnTheLastDayOfAShorterMonth() {
    // Born on 31 October, 4 months old on 28 February, or on 29 February in a leap year.
    #expect(Age(of: day(2026, 10, 31), on: day(2027, 2, 27)).months == 3)
    #expect(Age(of: day(2026, 10, 31), on: day(2027, 2, 28)).months == 4)
    #expect(Age(of: day(2027, 10, 31), on: day(2028, 2, 28)).months == 3)
    #expect(Age(of: day(2027, 10, 31), on: day(2028, 2, 29)).months == 4)
  }

  @Test func aLeapDayChildTurnsOneOnTheLastDayOfFebruary() {
    #expect(Age(of: day(2024, 2, 29), on: day(2025, 2, 27)).years == 0)
    #expect(Age(of: day(2024, 2, 29), on: day(2025, 2, 28)).years == 1)
  }
}
