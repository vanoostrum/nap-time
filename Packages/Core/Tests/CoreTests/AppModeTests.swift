import Core
import Foundation
import Testing

@Suite struct AppModeTests {
  @Test func notificationsAreOnlyEnabledInTheNormalMode() {
    #expect(AppMode.normal.areNotificationsEnabled)
    #expect(!AppMode.test(.standard).areNotificationsEnabled)
  }

  @Test func liveActivitiesAreOnlyEnabledInTheNormalMode() {
    #expect(AppMode.normal.areLiveActivitiesEnabled)
    #expect(!AppMode.test(.standard).areLiveActivitiesEnabled)
  }
}
