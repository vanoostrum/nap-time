import Foundation
import Testing

@testable import Core

@Suite struct SleepDurationTests {
  @Test(
    arguments: [
      (0, "0 m"), (59, "59 m"), (45, "45 m"), (60, "1 h 00 m"), (725, "12 h 05 m"), (134, "2 h 14 m"),
    ] as [(Int, String)])
  func aDurationReadsInHoursAndTwoDigitMinutes(minutes: Int, text: String) {
    #expect(SleepDuration.text(TimeInterval(minutes * 60)) == text)
    #expect(SleepDuration.text(TimeInterval(minutes * 60 + 59)) == text)
  }
}
