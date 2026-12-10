import Testing

@testable import Core

@Suite struct MainButtonGuardTests {
  /// Any instant works: the guard only compares the taps.
  private let first = ContinuousClock.now

  @Test("The first tap counts")
  func theFirstTapCounts() {
    var guardian = MainButtonGuard()
    let accepted = guardian.accepts(at: first)
    #expect(accepted)
  }

  @Test("A tap 499 ms after a counted tap is ignored, and a tap 500 ms after it counts")
  func aTapWithinTheIntervalIsIgnored() {
    var guardian = MainButtonGuard()
    _ = guardian.accepts(at: first)
    let early = guardian.accepts(at: first.advanced(by: .milliseconds(499)))
    let onTime = guardian.accepts(at: first.advanced(by: MainButtonGuard.interval))
    #expect(!early)
    #expect(onTime)
  }

  @Test("An ignored tap does not move the last counted tap")
  func anIgnoredTapDoesNotMoveTheLastCountedTap() {
    var guardian = MainButtonGuard()
    _ = guardian.accepts(at: first)
    let ignored = guardian.accepts(at: first.advanced(by: .milliseconds(300)))
    // 600 ms after the counted tap, though only 300 ms after the ignored one.
    let later = guardian.accepts(at: first.advanced(by: .milliseconds(600)))
    #expect(!ignored)
    #expect(later)
  }
}
