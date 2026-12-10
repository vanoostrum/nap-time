import Core
import SwiftUI

// Shared by the app, the widget extension, and `NapTimeUITests`, so the sleep timer looks the same in all three.

/// The colours of style B "Storybook", from `design/gallery.css`.
enum Theme {
  static let daySkyTop = Color(hex: 0x6FBEFF)
  static let daySkyMid = Color(hex: 0xBFE3FF)
  static let daySkyLow = Color(hex: 0xE4F4FF)
  static let cloud = Color.white
  static let sun = Color(hex: 0xFFD23F)
  static let dayHillBack = Color(hex: 0x86D27E)
  static let dayHillFront = Color(hex: 0x4DAE5B)
  static let nightSkyTop = Color(hex: 0x070B24)
  static let nightSkyMid = Color(hex: 0x121A3A)
  static let nightSkyLow = Color(hex: 0x24305E)
  static let star = Color(hex: 0xF2E3B8)
  static let duskSun = Color(hex: 0xFF8A3D)
  static let dawnSun = Color(hex: 0xFFB14E)
  /// The text of the sunset sky.
  static let duskInk = Color(hex: 0xFFF6E6)
  static let moon = Color(hex: 0xE9C77B)
  static let nightHillBack = Color(hex: 0x22405A)
  static let nightHillFront = Color(hex: 0x183248)
  static let cream = Color(hex: 0xE9DFC8)
  static let gold = Color(hex: 0xF2C879)
  static let goldShadow = Color(hex: 0x9C7A36)
  static let nightTab = Color(hex: 0x2A3360)
  private static let avatarNightColors = [Color(hex: 0x6E4A3A), Color(hex: 0x2E5248)]
  static let navy = Color(hex: 0x13355C)
  static let navyShadow = Color(hex: 0x0A1F38)
  private static let avatarColors = [Color(hex: 0xFF9F68), Color(hex: 0x9FE3C6)]
  static let inRange = Color(hex: 0x1E7F5C)
  static let tooLittle = Color(hex: 0xC8402A)
  static let tooMuch = Color(hex: 0x6A4BD8)
  static let rangeBand = Color(hex: 0xD6F3E6)
  static let soFar = Color(hex: 0xA9C7E8)
  /// The pale blue of a timeline track and a sleep on the day sheet.
  static let track = Color(hex: 0xEAF5FF)
  static let nap = Color(hex: 0xFF9F68)
  static let tooLittleShadow = Color(hex: 0x8A2A1B)
  static let handle = Color(hex: 0xC9D6E4)
  static let handleShadow = Color(hex: 0xA9B8C9)
  /// The text of the "Only on this phone" tag in Settings.
  static let tagInk = Color(hex: 0x5A6F88)
  static let scrim = Color(red: 10 / 255, green: 25 / 255, blue: 50 / 255).opacity(0.45)

  /// The colour of a child's avatar: the colours alternate in the order of the children.
  static func avatarColor(at index: Int, sky: SkyPhase = .day) -> Color {
    let colors = sky == .night ? avatarNightColors : avatarColors
    return colors[index % colors.count]
  }
}
