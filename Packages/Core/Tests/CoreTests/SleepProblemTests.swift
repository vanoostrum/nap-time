import Core
import Foundation
import Testing

@Suite struct SleepProblemTests {
  private let mila = UUID()

  @Test func eachProblemExplainsWhyTheSleepCannotSave() {
    #expect(
      SleepProblem.tooShort.text(childName: "Mila", in: amsterdam)
        == "Wake-up must be at least 1 minute after falling asleep.")
    #expect(SleepProblem.inTheFuture.text(childName: "Mila", in: amsterdam) == "This time is in the future.")
    #expect(SleepProblem.tooLong.text(childName: "Mila", in: amsterdam) == "A sleep can't be longer than 24 hours.")
    let night = ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00", .night, childID: mila)
    #expect(
      SleepProblem.overlaps(night).text(childName: "Mila", in: amsterdam)
        == "This overlaps Mila's night from 19:45 to 06:55.")
    let nap = Sleep(id: UUID(), childID: mila, start: date("2026-06-21T13:05:00+02:00"), end: nil, kind: .nap)
    #expect(
      SleepProblem.overlaps(nap).text(childName: "Mila", in: amsterdam)
        == "This overlaps Mila's nap from 13:05, still asleep.")
  }
}
