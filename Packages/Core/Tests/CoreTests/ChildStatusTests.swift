import Core
import Foundation
import Testing

@Suite struct ChildStatusTests {
  private let child = UUID()
  private let mila = UUID()
  private let now = date("2026-06-21T10:00:00+02:00")

  /// At 21:56 on 21 June the sunset phase runs, and a running night follows the sun.
  @Test func aRunningNightShowsItsWholeDurationAndTheSkyOfTheSun() {
    let status = ChildStatus(
      sleeps: [sleep("2026-06-21T19:42:00+02:00", nil, kind: .night), lastNight],
      now: date("2026-06-21T21:56:00+02:00"), in: amsterdam)
    #expect(status.isSleeping)
    #expect(status.sky == .sunset)
    #expect(status.line == "2 h 14 m · since 19:42")
    #expect(ChildStatus.heading(name: "Mila", isSleeping: status.isSleeping) == "Mila is sleeping")
  }

  @Test func aRunningNapShowsTheDaySky() {
    let status = ChildStatus(
      sleeps: [sleep("2026-06-21T13:05:00+02:00", nil, kind: .nap), lastNight],
      now: date("2026-06-21T13:50:00+02:00"), in: amsterdam)
    #expect(status.sky == .day)
    #expect(status.line == "45 m · since 13:05")
  }

  @Test func aRunningSleepOverTheCutShowsItsWholeDuration() {
    let status = ChildStatus(
      sleeps: [sleep("2026-06-21T17:00:00+02:00", nil, kind: .nap)], now: date("2026-06-21T18:30:00+02:00"),
      in: amsterdam)
    #expect(status.line == "1 h 30 m · since 17:00")
  }

  @Test func anAwakeChildShowsSinceOnlyForASleepThatEndedInThePast24Hours() {
    let awake = ChildStatus(sleeps: [lastNight], now: date("2026-06-21T10:00:00+02:00"), in: amsterdam)
    #expect(!awake.isSleeping)
    #expect(awake.sky == .day)
    #expect(awake.line == "since 06:55 · 11 h 10 m slept today")
    #expect(ChildStatus.heading(name: "Mila", isSleeping: awake.isSleeping) == "Mila is awake")

    let older = ChildStatus(sleeps: [lastNight], now: date("2026-06-22T07:00:00+02:00"), in: amsterdam)
    #expect(older.line == "0 m slept today")
  }

  @Test func aChildWithNoSleepsHasSlept0Minutes() {
    let status = ChildStatus(sleeps: [], now: date("2026-06-21T10:00:00+02:00"), in: amsterdam)
    #expect(status.line == "0 m slept today")
    #expect(status.sky == .day)
  }

  private var lastNight: Sleep { sleep("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00", kind: .night) }

  private func sleep(_ start: String, _ end: String?, kind: SleepKind = .nap) -> Sleep {
    Sleep(id: UUID(), childID: child, start: date(start), end: end.map(date), kind: kind)
  }

  /// Review focus 5.
  @Test func afterADeleteTheStatusLineFallsBackToThePreviousSleep() {
    let lastNight = ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00", .night, childID: mila)
    let nap = ended("2026-06-21T08:00:00+02:00", "2026-06-21T09:00:00+02:00", childID: mila)
    #expect(
      ChildStatus(sleeps: [nap, lastNight], now: now, in: amsterdam).line == "since 09:00 · 12 h 10 m slept today")
    #expect(ChildStatus(sleeps: [lastNight], now: now, in: amsterdam).line == "since 06:55 · 11 h 10 m slept today")
    #expect(ChildStatus(sleeps: [], now: now, in: amsterdam).line == "0 m slept today")
  }

  /// What the home screen shows for Mila with each seed at the time its UI test passes.
  @Test(arguments: [
    (Seed.family, "2026-06-21T10:00:00+02:00", "Mila is awake", "since 06:55 · 11 h 10 m slept today", SkyPhase.day),
    (.sleeping, "2026-06-21T23:30:00+02:00", "Mila is sleeping", "3 h 48 m · since 19:42", .night),
    (.napping, "2026-06-21T13:50:00+02:00", "Mila is sleeping", "45 m · since 13:05", .day),
    (.evening, "2026-06-21T22:05:00+02:00", "Mila is awake", "since 15:10 · 12 h 05 m slept today", .sunset),
    (.evening, "2026-06-21T23:30:00+02:00", "Mila is awake", "since 15:10 · 12 h 05 m slept today", .night),
    (.winterMorning, "2026-11-15T08:00:00+01:00", "Mila is awake", "since 06:40 · 10 h 52 m slept today", .sunrise),
  ])
  func milasStatusForEachSeed(seed: Seed, now: String, heading: String, line: String, sky: SkyPhase) {
    let childID = UUID()
    let sleeps = seedSleeps(seed, childIDs: [0: childID])
    let status = ChildStatus(sleeps: sleeps, now: date(now), in: amsterdam)
    #expect(ChildStatus.heading(name: "Mila", isSleeping: status.isSleeping) == heading)
    #expect(status.line == line)
    #expect(status.sky == sky)
  }
}
