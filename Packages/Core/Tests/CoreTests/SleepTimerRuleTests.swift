import Core
import Foundation
import Testing

@Suite struct SleepTimerRuleTests {
  private let utc = TimeZone(identifier: "UTC")!

  private let mila = UUID()

  private let noah = UUID()

  @Test(arguments: [
    ("2026-11-16T19:45:00+01:00", SleepKind.night, String?("2026-11-17T04:00:00+01:00")),
    ("2026-11-17T02:10:00+01:00", .night, "2026-11-17T04:00:00+01:00"),
    ("2026-11-17T04:30:00+01:00", .night, nil),
    ("2026-11-17T03:59:00+01:00", .night, "2026-11-17T04:00:00+01:00"),
    ("2026-11-17T04:00:00+01:00", .night, nil),
    ("2026-11-16T12:00:00+01:00", .night, "2026-11-17T04:00:00+01:00"),
    ("2026-11-16T11:59:00+01:00", .night, nil),
    ("2026-11-16T15:30:00+01:00", .night, "2026-11-17T04:00:00+01:00"),
    ("2026-11-16T13:05:00+01:00", .nap, nil),
  ])
  func theStartIsNowOrScheduledAt0400(start: String, kind: SleepKind, showsFrom: String?) {
    let sleep = runningSleep(start, kind, childID: mila)
    #expect(SleepTimerRule.start(for: sleep, now: date(start), in: amsterdam) == showsFrom.map(date))
  }

  @Test func aScheduledStartThatHasPassedIsNow() {
    let sleep = runningSleep("2026-11-16T19:45:00+01:00", .night, childID: mila)
    #expect(SleepTimerRule.start(for: sleep, now: date("2026-11-17T05:00:00+01:00"), in: amsterdam) == nil)
  }

  @Test func aNightBeforeTheStartOfSummerTimeShowsAt0400SummerTime() throws {
    let evening = runningSleep("2026-03-28T20:00:00+01:00", .night, childID: mila)
    let scheduled = SleepTimerRule.start(for: evening, now: evening.start, in: amsterdam)
    #expect(scheduled == date("2026-03-29T04:00:00+02:00"))
    #expect(try #require(scheduled).timeIntervalSince(evening.start) == TimeInterval(7 * 3600))

    let late = runningSleep("2026-03-29T01:30:00+01:00", .night, childID: mila)
    #expect(SleepTimerRule.start(for: late, now: late.start, in: amsterdam) == date("2026-03-29T04:00:00+02:00"))
  }

  @Test func aNightBeforeTheEndOfSummerTimeShowsAt0400WinterTime() throws {
    let evening = runningSleep("2026-10-24T20:00:00+02:00", .night, childID: mila)
    let scheduled = SleepTimerRule.start(for: evening, now: evening.start, in: amsterdam)
    #expect(scheduled == date("2026-10-25T04:00:00+01:00"))
    #expect(try #require(scheduled).timeIntervalSince(evening.start) == TimeInterval(9 * 3600))

    for start in ["2026-10-25T02:30:00+02:00", "2026-10-25T02:30:00+01:00"] {
      let sleep = runningSleep(start, .night, childID: mila)
      #expect(
        SleepTimerRule.start(for: sleep, now: sleep.start, in: amsterdam) == date("2026-10-25T04:00:00+01:00"))
    }
  }

  @Test func theStartRuleUsesTheGivenTimeZone() {
    let sleep = runningSleep("2026-11-16T18:45:00Z", .night, childID: mila)
    #expect(
      SleepTimerRule.start(for: sleep, now: sleep.start, in: amsterdam) == date("2026-11-17T04:00:00+01:00"))
    #expect(SleepTimerRule.start(for: sleep, now: sleep.start, in: utc) == date("2026-11-17T04:00:00Z"))
  }

  @Test func aTimerWithNoRunningSleepEnds() {
    let night = runningSleep("2026-11-16T19:45:00+01:00", .night, childID: mila)
    let timer = pending(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")
    var ended = night
    ended.end = date("2026-11-17T06:30:00+01:00")

    for sleeps in [[], [ended]] {
      let changes = SleepTimerRule.changes(
        timers: [timer], runningSleeps: sleeps, now: date("2026-11-17T06:31:00+01:00"), in: amsterdam)
      #expect(changes == [.end(id: "a")])
    }
  }

  /// Review focus 1: a night from 23:50 ends through "Wake up" at 02:00. The pending timer ends.
  @Test func aPendingNightTimerEndsWhenTheNightEndsBefore0400() {
    let night = runningSleep("2026-11-16T23:50:00+01:00", .night, childID: mila)
    let timer = pending(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")

    let changes = SleepTimerRule.changes(
      timers: [timer], runningSleeps: [], now: date("2026-11-17T02:00:00+01:00"), in: amsterdam)

    #expect(changes == [.end(id: "a")])
  }

  @Test func anEarlierStartWithTheSameShowTimeIsAnUpdate() {
    let night = runningSleep("2026-11-16T20:00:00+01:00", .night, childID: mila)
    let timer = pending(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")
    let moved = Sleep(id: night.id, childID: mila, start: date("2026-11-16T19:30:00+01:00"), end: nil, kind: .night)

    let changes = SleepTimerRule.changes(
      timers: [timer], runningSleeps: [moved], now: date("2026-11-16T21:00:00+01:00"), in: amsterdam)

    #expect(changes == [.update(id: "a", sleepID: night.id, start: moved.start, kind: .night)])
  }

  @Test func aTimerFollowsTheSleepThatTheMergeKeeps() {
    let own = runningSleep("2026-11-16T19:44:00+01:00", .night, childID: mila)
    let timer = pending(own, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")
    let kept = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)

    let changes = SleepTimerRule.changes(
      timers: [timer], runningSleeps: [kept], now: date("2026-11-16T21:00:00+01:00"), in: amsterdam)

    #expect(changes == [.update(id: "a", sleepID: kept.id, start: kept.start, kind: .night)])
  }

  @Test func aPendingNightThatBecomesANapShowsAtOnce() {
    let night = runningSleep("2026-11-16T20:30:00+01:00", .night, childID: mila)
    let timer = pending(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")
    let nap = Sleep(id: night.id, childID: mila, start: night.start, end: nil, kind: .nap)

    let changes = SleepTimerRule.changes(
      timers: [timer], runningSleeps: [nap], now: date("2026-11-16T21:00:00+01:00"), in: amsterdam)

    #expect(changes == [.replace(id: "a", sleepID: night.id, start: night.start, kind: .nap, showsFrom: nil)])
  }

  /// Review focus 3: the start of a pending night moves from 12:30 back to 11:50, so the night card shows at once.
  @Test func aNightStartThatMovesBefore1200ShowsAtOnce() {
    let night = runningSleep("2026-11-16T12:30:00+01:00", .night, childID: mila)
    let timer = pending(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")
    let moved = Sleep(id: night.id, childID: mila, start: date("2026-11-16T11:50:00+01:00"), end: nil, kind: .night)

    let changes = SleepTimerRule.changes(
      timers: [timer], runningSleeps: [moved], now: date("2026-11-16T13:00:00+01:00"), in: amsterdam)

    #expect(changes == [.replace(id: "a", sleepID: night.id, start: moved.start, kind: .night, showsFrom: nil)])
  }

  @Test(arguments: [
    ("2026-11-16T20:00:00+01:00", "2026-11-16T20:30:00+01:00"),
    ("2026-11-16T14:00:00+01:00", "2026-11-16T14:30:00+01:00"),
  ])
  func aShownNapThatBecomesANightIsScheduledAt0400(start: String, now: String) {
    let nap = runningSleep(start, .nap, childID: mila)
    let timer = shown(nap, id: "a")
    let night = Sleep(id: nap.id, childID: mila, start: nap.start, end: nil, kind: .night)

    let changes = SleepTimerRule.changes(timers: [timer], runningSleeps: [night], now: date(now), in: amsterdam)

    #expect(
      changes == [
        .replace(id: "a", sleepID: nap.id, start: nap.start, kind: .night, showsFrom: date("2026-11-17T04:00:00+01:00"))
      ])
  }

  @Test func aMatchingTimerAndASleepWithoutATimerGiveNoChange() {
    let night = runningSleep("2026-11-16T19:45:00+01:00", .night, childID: mila)
    let nap = runningSleep("2026-11-16T13:05:00+01:00", .nap, childID: noah)
    let timer = pending(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")

    let changes = SleepTimerRule.changes(
      timers: [timer], runningSleeps: [night, nap], now: date("2026-11-16T21:00:00+01:00"), in: amsterdam)

    #expect(changes.isEmpty)
  }

  @Test func aShownNightTimerAfter0400GivesNoChange() {
    let night = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)
    let timer = shown(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")

    let changes = SleepTimerRule.changes(
      timers: [timer], runningSleeps: [night], now: date("2026-11-17T04:10:00+01:00"), in: amsterdam)

    #expect(changes.isEmpty)
  }

  @Test func ofTwoTimersTheOneWithTheRunningSleepsIdStays() {
    let night = runningSleep("2026-11-16T19:44:00+01:00", .night, childID: mila)
    let other = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)
    let keep = pending(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "b")
    let drop = pending(other, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")

    let changes = SleepTimerRule.changes(
      timers: [drop, keep], runningSleeps: [night], now: date("2026-11-16T21:00:00+01:00"), in: amsterdam)

    #expect(changes == [.end(id: "a")])
  }

  @Test func ofTwoTimersWithTheRunningSleepsIdTheEarliestStartStays() {
    let night = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)
    let early = pending(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "b")
    let late = SleepTimerSnapshot(
      id: "a", childID: mila, sleepID: night.id, start: date("2026-11-16T19:44:00+01:00"), kind: .night,
      showsFrom: date("2026-11-17T04:00:00+01:00"), isShowing: false)

    let changes = SleepTimerRule.changes(
      timers: [late, early], runningSleeps: [night], now: date("2026-11-16T21:00:00+01:00"), in: amsterdam)

    #expect(changes == [.end(id: "a")])
  }

  @Test func ofTwoEqualTimersTheLowestIdStays() {
    let night = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)
    let first = shown(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")
    let duplicate = shown(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "b")

    let changes = SleepTimerRule.changes(
      timers: [duplicate, first], runningSleeps: [night], now: date("2026-11-17T04:10:00+01:00"), in: amsterdam)

    #expect(changes == [.end(id: "b")])
  }

  /// Criterion 24 and review focus 2: the partner's wake and nap reach this phone in one reconcile.
  @Test func aLaterSleepOfTheChildEndsTheTimerAndGetsNoTimer() {
    let night = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)
    let timer = shown(night, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")
    var ended = night
    ended.end = date("2026-11-17T06:30:00+01:00")
    let nap = runningSleep("2026-11-17T09:00:00+01:00", .nap, childID: mila)

    let changes = SleepTimerRule.changes(
      timers: [timer], runningSleeps: [ended, nap], now: date("2026-11-17T09:05:00+01:00"), in: amsterdam)

    #expect(changes == [.end(id: "a")])
  }

  /// Review focus 4: Mila and Noah both sleep, and Noah wakes. Only Noah's timer ends.
  @Test func onlyTheTimerOfTheChildThatWokeEnds() {
    let milaNight = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)
    let noahNight = runningSleep("2026-11-16T19:50:00+01:00", .night, childID: noah)
    let milaTimer = shown(milaNight, showsFrom: "2026-11-17T04:00:00+01:00", id: "a")
    let noahTimer = shown(noahNight, showsFrom: "2026-11-17T04:00:00+01:00", id: "b")

    let changes = SleepTimerRule.changes(
      timers: [milaTimer, noahTimer], runningSleeps: [milaNight], now: date("2026-11-17T06:00:00+01:00"),
      in: amsterdam)

    #expect(changes == [.end(id: "b")])
  }

  @Test("\"Sleep time\" or \"Nap time\" asks a timer for the child's running sleep")
  func theMainButtonAsksATimerForTheRunningSleep() {
    let night = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)
    var lastNight = runningSleep("2026-11-15T19:30:00+01:00", .night, childID: mila)
    lastNight.end = date("2026-11-16T06:30:00+01:00")
    #expect(SleepTimerRule.requestedSleep(childSleeps: [lastNight, night], timerSleepIDs: []) == night)
  }

  @Test("A second tap asks no second timer for a sleep that already has one")
  func aSleepWithATimerGetsNoSecondOne() {
    let night = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)
    #expect(SleepTimerRule.requestedSleep(childSleeps: [night], timerSleepIDs: [UUID(), night.id]) == nil)
  }

  @Test("With no running sleep, no timer is asked")
  func noRunningSleepAsksNoTimer() {
    var lastNight = runningSleep("2026-11-15T19:30:00+01:00", .night, childID: mila)
    lastNight.end = date("2026-11-16T06:30:00+01:00")
    #expect(SleepTimerRule.requestedSleep(childSleeps: [lastNight], timerSleepIDs: []) == nil)
  }

  @Test func awakeOnTheRunningSleepEndsItAndClosesTheTimer() {
    let night = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)
    var endSleepCalls = 0

    let outcome = SleepTimerRule.awake(sleepID: night.id, childSleeps: [night]) { endSleepCalls += 1 }

    guard case .sleepEnded = outcome else {
      Issue.record("Expected sleepEnded, got \(outcome)")
      return
    }
    #expect(endSleepCalls == 1)
    #expect(outcome.closesTimer)
  }

  @Test func awakeOnASleepThatIsNotRunningEndsNothingAndClosesTheTimer() {
    let night = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)
    var ended = night
    ended.end = date("2026-11-17T06:30:00+01:00")
    let nap = runningSleep("2026-11-17T09:00:00+01:00", .nap, childID: mila)
    // Review focus 3: the other phone ended the sleep. 4: a merge deleted it. 5: the partner started a nap.
    let cases: [[Sleep]] = [[ended], [], [nap, ended]]

    for childSleeps in cases {
      var endSleepCalls = 0

      let outcome = SleepTimerRule.awake(sleepID: night.id, childSleeps: childSleeps) { endSleepCalls += 1 }

      guard case .sleepAlreadyEnded = outcome else {
        Issue.record("Expected sleepAlreadyEnded for \(childSleeps), got \(outcome)")
        continue
      }
      #expect(endSleepCalls == 0)
      #expect(outcome.closesTimer)
    }
  }

  @Test func awakeWhenTheStoreDidNotLoadEndsNothingAndKeepsTheTimer() {
    var endSleepCalls = 0

    let outcome = SleepTimerRule.awake(sleepID: UUID(), childSleeps: nil) { endSleepCalls += 1 }

    guard case .storeNotLoaded = outcome else {
      Issue.record("Expected storeNotLoaded, got \(outcome)")
      return
    }
    #expect(endSleepCalls == 0)
    #expect(!outcome.closesTimer)
  }

  @Test func awakeWhenEndingTheSleepFailsKeepsTheTimerAndCarriesTheError() {
    let night = runningSleep("2026-11-16T19:42:00+01:00", .night, childID: mila)
    var endSleepCalls = 0

    let outcome = SleepTimerRule.awake(sleepID: night.id, childSleeps: [night]) {
      endSleepCalls += 1
      throw SaveFailed()
    }

    guard case .endFailed(let error) = outcome else {
      Issue.record("Expected endFailed, got \(outcome)")
      return
    }
    #expect(error is SaveFailed)
    #expect(endSleepCalls == 1)
    #expect(!outcome.closesTimer)
  }

  private func pending(_ sleep: Sleep, showsFrom: String, id: String) -> SleepTimerSnapshot {
    SleepTimerSnapshot(
      id: id, childID: sleep.childID, sleepID: sleep.id, start: sleep.start, kind: sleep.kind,
      showsFrom: date(showsFrom), isShowing: false)
  }

  private func shown(_ sleep: Sleep, showsFrom: String? = nil, id: String) -> SleepTimerSnapshot {
    SleepTimerSnapshot(
      id: id, childID: sleep.childID, sleepID: sleep.id, start: sleep.start, kind: sleep.kind,
      showsFrom: showsFrom.map(date), isShowing: true)
  }
}

private struct SaveFailed: Error {}
