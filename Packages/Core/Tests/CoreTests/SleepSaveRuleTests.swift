import Core
import Foundation
import Testing

@Suite struct SleepSaveRuleTests {
  private let mila = UUID()

  private let noah = UUID()

  private let now = date("2026-06-21T10:00:00+02:00")

  @Test func aSleepOf59SecondsIsTooShortAnd60SecondsIsNot() {
    let start = date("2026-06-21T09:00:00+02:00")
    #expect(problem(endedSleep(start, start.addingTimeInterval(59))) == .tooShort)
    #expect(problem(endedSleep(start, start.addingTimeInterval(60))) == nil)
  }

  @Test func aWakeUpBeforeTheStartIsTooShort() {
    #expect(problem(ended("2026-06-21T09:00:00+02:00", "2026-06-21T08:00:00+02:00", childID: mila)) == .tooShort)
  }

  @Test func aWakeUpAtNowSavesAnd1MinuteLaterIsInTheFuture() {
    #expect(problem(ended("2026-06-21T09:00:00+02:00", "2026-06-21T10:00:00+02:00", childID: mila)) == nil)
    #expect(problem(ended("2026-06-21T09:00:00+02:00", "2026-06-21T10:01:00+02:00", childID: mila)) == .inTheFuture)
  }

  @Test func aStartInTheFutureIsInTheFuture() {
    #expect(problem(ended("2026-06-21T10:01:00+02:00", "2026-06-21T10:30:00+02:00", childID: mila)) == .inTheFuture)
  }

  @Test func aSleepOf24HoursSavesAnd24Hours1MinuteIsTooLong() {
    #expect(problem(ended("2026-06-20T09:00:00+02:00", "2026-06-21T09:00:00+02:00", childID: mila)) == nil)
    #expect(problem(ended("2026-06-20T09:00:00+02:00", "2026-06-21T09:01:00+02:00", childID: mila)) == .tooLong)
  }

  @Test func aSavedSleepOf25HoursIsRefusedUntilItIsShortenedTo24Hours() {
    let saved = ended("2026-06-20T08:00:00+02:00", "2026-06-21T09:00:00+02:00", childID: mila)
    #expect(problem(saved) == .tooLong)
    var shortened = saved
    shortened.start = date("2026-06-20T09:00:00+02:00")
    #expect(problem(shortened, others: [saved]) == nil)
  }

  @Test func theFirstProblemInTheOrderShows() {
    // Under 1 minute and in the future: under 1 minute shows.
    #expect(problem(ended("2026-06-21T11:00:00+02:00", "2026-06-21T11:00:30+02:00", childID: mila)) == .tooShort)
    // In the future and over 24 hours: in the future shows.
    #expect(problem(ended("2026-06-20T09:00:00+02:00", "2026-06-21T11:00:00+02:00", childID: mila)) == .inTheFuture)
    // Over 24 hours and an overlap: over 24 hours shows.
    let other = ended("2026-06-20T13:00:00+02:00", "2026-06-20T14:00:00+02:00", childID: mila)
    #expect(
      problem(ended("2026-06-20T08:00:00+02:00", "2026-06-21T09:00:00+02:00", childID: mila), others: [other])
        == .tooLong)
  }

  @Test func anOverlapWithAnEndedSleepNamesThatSleep() {
    let lastNight = ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00", .night, childID: mila)
    let new = ended("2026-06-21T06:30:00+02:00", "2026-06-21T07:30:00+02:00", childID: mila)
    #expect(problem(new, others: [lastNight], now: date("2026-06-21T07:30:00+02:00")) == .overlaps(lastNight))
  }

  @Test func anOverlapWithARunningSleepCountsItUntilNow() {
    let running = Sleep(id: UUID(), childID: mila, start: date("2026-06-21T09:30:00+02:00"), end: nil, kind: .nap)
    #expect(
      problem(ended("2026-06-21T09:00:00+02:00", "2026-06-21T09:31:00+02:00", childID: mila), others: [running])
        == .overlaps(running))
    #expect(
      problem(ended("2026-06-21T09:00:00+02:00", "2026-06-21T09:30:00+02:00", childID: mila), others: [running]) == nil)
  }

  @Test func aSleepThatTouchesAnotherEndToStartDoesNotOverlap() {
    let nap = ended("2026-06-21T08:00:00+02:00", "2026-06-21T09:00:00+02:00", childID: mila)
    #expect(
      problem(ended("2026-06-21T09:00:00+02:00", "2026-06-21T10:00:00+02:00", childID: mila), others: [nap]) == nil)
    #expect(
      problem(ended("2026-06-21T07:00:00+02:00", "2026-06-21T08:00:00+02:00", childID: mila), others: [nap]) == nil)
  }

  @Test func aSleepOfAnotherChildNeverOverlaps() {
    let noahsNap = Sleep(
      id: UUID(), childID: noah, start: date("2026-06-21T08:00:00+02:00"), end: date("2026-06-21T09:30:00+02:00"),
      kind: .nap)
    #expect(
      problem(ended("2026-06-21T09:00:00+02:00", "2026-06-21T10:00:00+02:00", childID: mila), others: [noahsNap]) == nil
    )
  }

  @Test func theEditedSleepNeverOverlapsItself() {
    let saved = ended("2026-06-21T08:00:00+02:00", "2026-06-21T09:00:00+02:00", childID: mila)
    var edited = saved
    edited.end = date("2026-06-21T09:30:00+02:00")
    #expect(problem(edited, others: [saved]) == nil)
  }

  /// Review focus 1: a night that now ends after the next nap starts overlaps that nap.
  @Test func aNightMovedPastTheStartOfTheNextNapOverlapsIt() {
    let night = ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00", .night, childID: mila)
    let nap = ended("2026-06-21T08:00:00+02:00", "2026-06-21T09:00:00+02:00", childID: mila)
    var edited = night
    edited.end = date("2026-06-21T08:15:00+02:00")
    #expect(problem(edited, others: [night, nap]) == .overlaps(nap))
  }

  @Test func aRunningSleepThatStarted30SecondsAgoSaves() {
    let running = Sleep(id: UUID(), childID: mila, start: now.addingTimeInterval(-30), end: nil, kind: .nap)
    #expect(problem(running) == nil)
  }

  @Test func aRunningSleepOfOver24HoursSaves() {
    let running = Sleep(
      id: UUID(), childID: mila, start: now.addingTimeInterval(-25 * 3600), end: nil, kind: .night)
    #expect(problem(running) == nil)
  }

  @Test func aRunningSleepWithAStartInTheFutureIsInTheFuture() {
    let running = Sleep(id: UUID(), childID: mila, start: now.addingTimeInterval(60), end: nil, kind: .nap)
    #expect(problem(running) == .inTheFuture)
  }

  /// Review focus 3.
  @Test func aRunningStartMovedBackOverThePreviousSleepOverlapsIt() {
    let lastNight = ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00", .night, childID: mila)
    let running = Sleep(id: UUID(), childID: mila, start: date("2026-06-21T19:42:00+02:00"), end: nil, kind: .night)
    let atNight = date("2026-06-21T21:56:00+02:00")
    var moved = running
    moved.start = date("2026-06-21T06:00:00+02:00")
    #expect(problem(moved, others: [lastNight, running], now: atNight) == .overlaps(lastNight))
    moved.start = date("2026-06-21T06:55:00+02:00")
    #expect(problem(moved, others: [lastNight, running], now: atNight) == nil)
  }

  /// Review focus 2: "Woke earlier?" with a wake-up before the start, or within 1 minute of it.
  @Test func wokeEarlierBeforeOrJustAfterTheStartIsTooShort() {
    let running = Sleep(id: UUID(), childID: mila, start: date("2026-06-21T09:00:00+02:00"), end: nil, kind: .nap)
    var woke = running
    woke.end = date("2026-06-21T08:59:00+02:00")
    #expect(problem(woke, others: [running]) == .tooShort)
    woke.end = date("2026-06-21T09:00:30+02:00")
    #expect(problem(woke, others: [running]) == .tooShort)
    woke.end = date("2026-06-21T09:01:00+02:00")
    #expect(problem(woke, others: [running]) == nil)
  }

  private func problem(_ sleep: Sleep, others: [Sleep] = [], now: Date? = nil) -> SleepProblem? {
    SleepSaveRule.problem(of: sleep, among: others, now: now ?? self.now)
  }

  private func endedSleep(_ start: Date, _ end: Date, kind: SleepKind = .nap) -> Sleep {
    Sleep(id: UUID(), childID: mila, start: start, end: end, kind: kind)
  }
}
