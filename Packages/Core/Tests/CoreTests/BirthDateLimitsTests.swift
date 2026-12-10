import Core
import Foundation
import Testing

@Suite struct BirthDateLimitsTests {
  @Test func addAllowsTheDayAfterTheDateSevenYearsAgoUpToToday() {
    let limits = BirthDateLimits.forAdding(today: day(2026, 6, 21))
    #expect(limits.lowerBound == day(2019, 6, 22))
    #expect(limits.upperBound == day(2026, 6, 21))
    #expect(!limits.contains(day(2019, 6, 21)))
    #expect(limits.contains(day(2019, 6, 22)))
    #expect(!limits.contains(day(2026, 6, 22)))
  }

  @Test func onTheLeapDayTheEarliestDateIsTheFirstOfMarch() {
    let limits = BirthDateLimits.forAdding(today: day(2028, 2, 29))
    #expect(limits.lowerBound == day(2021, 3, 1))
    #expect(!limits.contains(day(2021, 2, 28)))
  }

  @Test func editKeepsASavedBirthdateOlderThanSevenYears() {
    let saved = day(2019, 6, 20)  // 7 years and 1 day before 21 June 2026
    let limits = BirthDateLimits.forEditing(saved: saved, today: day(2026, 6, 21))
    #expect(limits.lowerBound == saved)
    #expect(limits.upperBound == day(2026, 6, 21))
  }

  @Test("The wheel opens on the chosen birthdate, or on today, inside the limits")
  func theWheelOpensOnTheChosenDateOrTodayInsideTheLimits() {
    let today = day(2026, 6, 21)
    let limits = BirthDateLimits.forAdding(today: today)
    #expect(BirthDateLimits.wheelStart(chosen: nil, today: today, limits: limits) == today)
    #expect(BirthDateLimits.wheelStart(chosen: day(2025, 3, 12), today: today, limits: limits) == day(2025, 3, 12))
    #expect(BirthDateLimits.wheelStart(chosen: day(2019, 1, 1), today: today, limits: limits) == limits.lowerBound)
    let older = day(2019, 6, 21)...day(2026, 6, 20)
    #expect(BirthDateLimits.wheelStart(chosen: nil, today: today, limits: older) == older.upperBound)
  }

  @Test func editWithAYoungChildUsesTheAddLimits() {
    let limits = BirthDateLimits.forEditing(saved: day(2024, 6, 21), today: day(2026, 6, 21))
    #expect(limits.lowerBound == day(2019, 6, 22))
    #expect(limits.upperBound == day(2026, 6, 21))
  }
}
