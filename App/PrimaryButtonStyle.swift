import SwiftUI

/// The big pill button: navy, or red for a destructive action, grey when disabled.
struct PrimaryButtonStyle: ButtonStyle {
  var destructive = false
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    let fill = isEnabled ? (destructive ? Theme.tooLittle : Theme.navy) : Theme.handle
    let shadow = isEnabled ? (destructive ? Theme.tooLittleShadow : Theme.navyShadow) : Theme.handleShadow
    configuration.label
      .font(.baloo(26, .extraBold))
      .foregroundStyle(.white)
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 20)
      .padding(.vertical, 12)
      .frame(maxWidth: .infinity, minHeight: 72)
      .background(Capsule().fill(fill))
      .background(Capsule().fill(shadow).offset(y: 6))
      .offset(y: configuration.isPressed ? 3 : 0)
  }
}
