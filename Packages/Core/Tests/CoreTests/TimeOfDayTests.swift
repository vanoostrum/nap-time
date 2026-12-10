import Foundation
import Testing

@testable import Core

@Suite struct TimeOfDayTests {
  @Test(arguments: [
    (TimeOfDay(hour: 19, minute: 47, second: 30), TimeOfDay(hour: 19, minute: 50)),
    (TimeOfDay(hour: 19, minute: 47, second: 29), TimeOfDay(hour: 19, minute: 45)),
    (TimeOfDay(hour: 23, minute: 57, second: 30), TimeOfDay(hour: 0, minute: 0)),
    (TimeOfDay(hour: 6, minute: 30), TimeOfDay(hour: 6, minute: 30)),
  ])
  func roundingIsToTheNearest5MinutesHalfUp(time: TimeOfDay, rounded: TimeOfDay) {
    #expect(time.roundedToFiveMinutes == rounded)
  }
}
