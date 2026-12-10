import Core
import Foundation
import Testing

@Suite struct DeleteTextTests {
  @Test func aChildDeleteTextNamesWhereTheSleepsGo() {
    #expect(
      DeleteText.child(name: "Mila", onlyOnThisPhone: false)
        == "This deletes Mila and all of Mila's sleeps, on both phones. You cannot undo this.")
    #expect(
      DeleteText.child(name: "Lou", onlyOnThisPhone: true)
        == "This deletes Lou and all of Lou's sleeps, on this phone. You cannot undo this.")
  }

  @Test func aSleepDeleteTextNamesTheSleepItsTimesAndWhereItGoes() {
    let night = Sleep(
      id: UUID(), childID: UUID(), start: date("2026-06-20T19:45:00+02:00"), end: date("2026-06-21T06:55:00+02:00"),
      kind: .night)
    #expect(
      DeleteText.sleep(night, name: "Mila", onlyOnThisPhone: false, now: night.end!, in: amsterdam)
        == "This deletes Mila's night from 19:45 to 06:55, on both phones. You cannot undo this.")
    let nap = Sleep(
      id: UUID(), childID: UUID(), start: date("2026-06-21T13:00:00+02:00"), end: date("2026-06-21T14:00:00+02:00"),
      kind: .nap)
    #expect(
      DeleteText.sleep(nap, name: "Lou", onlyOnThisPhone: true, now: nap.end!, in: amsterdam)
        == "This deletes Lou's nap from 13:00 to 14:00, on this phone. You cannot undo this.")
    let running = Sleep(id: UUID(), childID: UUID(), start: nap.start, end: nil, kind: .nap)
    #expect(
      DeleteText.sleep(
        running, name: "Lou", onlyOnThisPhone: true, now: date("2026-06-21T13:30:00+02:00"), in: amsterdam)
        == "This deletes Lou's nap from 13:00 to 13:30, on this phone. You cannot undo this.")
  }
}
