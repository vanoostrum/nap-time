import Core
import Foundation
import Testing

@Suite struct SleepFormModeTests {
  private let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
  private let mila = UUID()
  /// Sunday 21 June 2026, 21:56 and 30 seconds in Amsterdam.
  private let now = date("2026-06-21T21:56:30+02:00")

  // MARK: The status line

  @Test("The status line opens the running sleep, and saving keeps it running")
  func theStatusLineOpensTheRunningSleep() {
    let lastNight = ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00")
    let tonight = running(from: "2026-06-21T19:42:00+02:00")
    #expect(SleepFormMode.statusLine(childSleeps: [lastNight, tonight]) == .runningStart(tonight))
  }

  @Test("With no running sleep, the status line opens the last sleep, in any order")
  func theStatusLineOpensTheLastSleep() {
    let lastNight = ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00")
    let nap = ended("2026-06-21T13:05:00+02:00", "2026-06-21T14:00:00+02:00")
    #expect(SleepFormMode.statusLine(childSleeps: [lastNight, nap]) == .edit(nap))
    #expect(SleepFormMode.statusLine(childSleeps: [nap, lastNight]) == .edit(nap))
  }

  @Test("With no sleeps, the status line opens nothing")
  func theStatusLineWithNoSleepsOpensNothing() {
    #expect(SleepFormMode.statusLine(childSleeps: []) == nil)
  }

  // MARK: The sleep link

  @Test("While a sleep runs, the sleep link is \"Woke earlier?\" for that sleep")
  func theSleepLinkWhileASleepRunsIsWokeEarlier() {
    let tonight = running(from: "2026-06-21T19:42:00+02:00")
    let mode = SleepFormMode.sleepLink(childID: mila, childSleeps: [tonight], now: now, in: amsterdam)
    #expect(mode == .wokeEarlier(tonight))
  }

  @Test("While the child is awake, the sleep link adds a sleep with the start values of today")
  func theSleepLinkWhileAwakeAddsASleep() {
    let lastNight = ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00")
    let mode = SleepFormMode.sleepLink(childID: mila, childSleeps: [lastNight], now: now, in: amsterdam)
    #expect(mode == .new(SleepStartValues.today(now: now, in: amsterdam), childID: mila))
    #expect(mode.childID == mila)
  }

  // MARK: Editing a sleep

  @Test("Editing a running sleep keeps it running, and editing an ended sleep can delete it")
  func editingFollowsWhetherTheSleepRuns() {
    let tonight = running(from: "2026-06-21T19:42:00+02:00")
    let lastNight = ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00")
    #expect(SleepFormMode.editing(tonight) == .runningStart(tonight))
    #expect(SleepFormMode.editing(lastNight) == .edit(lastNight))
    #expect(SleepFormMode.editing(lastNight).childID == mila)
  }

  // MARK: Start values

  @Test("A new sleep starts with the given values, a new id, and the guessed type")
  func aNewSleepStartsWithTheGivenValues() {
    let values = SleepStartValues.today(now: now, in: amsterdam)
    let form = SleepFormMode.new(values, childID: mila).startValues(now: now, in: amsterdam)
    #expect(form.sleepID == nil)
    #expect(form.fellAsleep == values.fellAsleep)
    #expect(form.wokeUp == values.wokeUp)
    #expect(form.kind == nil)
  }

  @Test("Editing an ended sleep starts with its saved times and type")
  func editingStartsWithTheSavedSleep() {
    let lastNight = ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00")
    let form = SleepFormMode.edit(lastNight).startValues(now: now, in: amsterdam)
    #expect(form.sleepID == lastNight.id)
    #expect(form.fellAsleep == lastNight.start)
    #expect(form.wokeUp == lastNight.end)
    #expect(form.kind == lastNight.kind)
  }

  @Test("\"Woke earlier?\" starts with the wake-up at now without its seconds, because the pickers are to the minute")
  func wokeEarlierDropsTheSeconds() {
    let tonight = running(from: "2026-06-21T19:42:00+02:00")
    let form = SleepFormMode.wokeEarlier(tonight).startValues(now: now, in: amsterdam)
    #expect(form.sleepID == tonight.id)
    #expect(form.fellAsleep == tonight.start)
    #expect(form.wokeUp == date("2026-06-21T21:56:00+02:00"))
    #expect(form.kind == .night)
  }

  @Test("Editing the running sleep starts with no wake-up, so the sleep keeps running")
  func editingTheRunningSleepHasNoWakeUp() {
    let tonight = running(from: "2026-06-21T19:42:00+02:00")
    let form = SleepFormMode.runningStart(tonight).startValues(now: now, in: amsterdam)
    #expect(form.sleepID == tonight.id)
    #expect(form.fellAsleep == tonight.start)
    #expect(form.wokeUp == nil)
    #expect(form.kind == .night)
  }

  // MARK: Duration hints

  @Test("A new or an ended sleep shows its length")
  func aNewOrEndedSleepShowsItsLength() {
    let start = date("2026-06-21T13:00:00+02:00")
    let end = date("2026-06-21T14:00:00+02:00")
    let values = SleepStartValues(fellAsleep: start, wokeUp: end, kind: .nap)
    let lastNight = ended("2026-06-20T19:45:00+02:00", "2026-06-21T06:55:00+02:00")
    let new = SleepFormMode.new(values, childID: mila)
    #expect(new.durationHint(start: start, end: end, now: now, name: "Mila") == "1 h 00 m of sleep")
    #expect(
      SleepFormMode.edit(lastNight).durationHint(start: start, end: end, now: now, name: "Mila") == "1 h 00 m of sleep")
  }

  @Test("\"Woke earlier?\" says that the child is awake after the save")
  func wokeEarlierSaysTheChildIsAwakeAfterTheSave() {
    let tonight = running(from: "2026-06-21T19:42:00+02:00")
    let hint = SleepFormMode.wokeEarlier(tonight).durationHint(
      start: tonight.start, end: date("2026-06-21T21:56:00+02:00"), now: now, name: "Mila")
    #expect(hint == "2 h 14 m of sleep. Mila is awake after you save.")
  }

  @Test("A running sleep counts until now, so far")
  func aRunningSleepCountsUntilNow() {
    let tonight = running(from: "2026-06-21T19:20:00+02:00")
    let hint = SleepFormMode.runningStart(tonight).durationHint(
      start: tonight.start, end: nil, now: date("2026-06-21T21:56:00+02:00"), name: "Mila")
    #expect(hint == "2 h 36 m so far")
  }

  // MARK: Helpers

  private func ended(_ start: String, _ end: String) -> Sleep {
    Sleep(id: UUID(), childID: mila, start: date(start), end: date(end), kind: .night)
  }

  private func running(from start: String) -> Sleep {
    Sleep(id: UUID(), childID: mila, start: date(start), end: nil, kind: .night)
  }
}
