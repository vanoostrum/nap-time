import Foundation
import Testing

@testable import Core

@Suite struct TimelineTests {
  private let child = UUID()

  /// Mila's birthdate: 1 year old in November 2026, so 11–14 h.
  private let mila = CalendarDate(year: 2025, month: 3, day: 12)!

  /// Sunday 8 November 2026, 19:30: the week of Mon 2 – Sun 8 Nov has ended.
  private let sundayEvening = "2026-11-08T19:30:00+01:00"

  @Test func aSleepInsideOneDayIsOneSegmentAtItsClockTime() {
    let night = ended("2026-11-02T20:54:00+01:00", "2026-11-03T06:12:00+01:00", .night, childID: child)
    let nap = ended("2026-11-03T13:30:00+01:00", "2026-11-03T14:24:00+01:00", childID: child)
    let segments = Timeline.segments(on: tuesday, sleeps: [nap, night], now: date(sundayEvening), in: amsterdam)
    #expect(segments.count == 2)
    #expect(segments[0].kind == .night)
    #expect(isClose(segments[0].from, 2.9))
    #expect(isClose(segments[0].length, 9.3))
    #expect(segments[1].kind == .nap)
    #expect(isClose(segments[1].from, 19.5))
    #expect(isClose(segments[1].length, 0.9))
  }

  /// Criterion 8.
  @Test func aSleepAcross1800IsCutIntoAPartOnEachDay() {
    let nap = ended("2026-11-03T17:30:00+01:00", "2026-11-03T18:30:00+01:00", childID: child)
    let now = date(sundayEvening)
    let onTuesday = Timeline.segments(on: tuesday, sleeps: [nap], now: now, in: amsterdam)
    let onWednesday = Timeline.segments(on: wednesday, sleeps: [nap], now: now, in: amsterdam)
    #expect(onTuesday.count == 1)
    #expect(isClose(onTuesday[0].from, 23.5))
    #expect(isClose(onTuesday[0].length, 0.5))
    #expect(onWednesday.count == 1)
    #expect(isClose(onWednesday[0].from, 0))
    #expect(isClose(onWednesday[0].length, 0.5))
  }

  @Test func aRunningSleepRunsUntilNow() {
    let running = Sleep(
      id: UUID(), childID: child, start: date("2026-06-21T19:42:00+02:00"), end: nil, kind: .night)
    let segments = Timeline.segments(
      on: SleepDay(named: day(2026, 6, 22)), sleeps: [running], now: date("2026-06-21T21:56:00+02:00"), in: amsterdam)
    #expect(segments.count == 1)
    #expect(isClose(segments[0].from, 1.7))
    #expect(isClose(segments[0].length, 2 + 14 / 60))
  }

  @Test func onTheDayTheClockGoesBackTheSegmentSitsAtItsClockTimesAndTheTotalKeepsTheRealDuration() {
    // The clock goes back at 03:00 on Sunday 25 October 2026: 20:00 to 07:00 is 12 real hours.
    let night = ended("2026-10-24T20:00:00+02:00", "2026-10-25T07:00:00+01:00", .night, childID: child)
    let sunday = SleepDay(named: day(2026, 10, 25))
    let now = date("2026-10-26T10:00:00+01:00")
    let segments = Timeline.segments(on: sunday, sleeps: [night], now: now, in: amsterdam)
    #expect(isClose(segments[0].from, 2))
    #expect(isClose(segments[0].length, 11))
    let sheet = DaySheet(sleepDay: sunday, sleeps: [night], birthDate: mila, now: now, in: amsterdam)
    #expect(sheet.summary == "12 h 00 m slept in total")
    #expect(sheet.items[0].duration == "12 h 00 m")
  }

  @Test func aPastWeekHasSevenRows() {
    let week = Week(containing: tuesday)
    let rows = Timeline.rows(of: week, sleeps: [], now: date(sundayEvening), in: amsterdam)
    #expect(rows.map(\.sleepDay) == week.days)
    #expect(rows[0].accessibilityLabel == "Monday 2 Nov details")
    #expect(rows[0].segments.isEmpty)
  }

  @Test func theCurrentWeekHasRowsUpToTheCurrentSleepDay() {
    let now = date("2026-11-11T10:00:00+01:00")
    let rows = Timeline.rows(of: Week.current(now: now, in: amsterdam), sleeps: [], now: now, in: amsterdam)
    #expect(rows.map(\.sleepDay.name) == [day(2026, 11, 9), day(2026, 11, 10), day(2026, 11, 11)])
  }

  private var tuesday: SleepDay { SleepDay(named: day(2026, 11, 3)) }

  private var wednesday: SleepDay { SleepDay(named: day(2026, 11, 4)) }

  private func isClose(_ value: Double, _ expected: Double) -> Bool {
    abs(value - expected) < 0.001
  }
}
