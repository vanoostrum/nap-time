import Core
import Foundation
import Testing

@Suite struct NudgeIDTests {
  @Test func theLongSleepNudgeIdIsLongSleepAndTheSleepId() {
    let id = UUID()
    #expect(NudgeID.longSleep(sleepID: id) == "long-sleep-\(id.uuidString)")
  }
}
