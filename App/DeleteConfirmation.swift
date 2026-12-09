import SwiftUI

/// The delete confirmation over a form: the dimmed form, and a white card at the bottom with the question, what the
/// delete removes, the red delete button, and "Cancel".
struct DeleteConfirmation: View {
  let title: String
  let text: String
  let buttonTitle: String
  let onDelete: () -> Void
  let onCancel: () -> Void

  var body: some View {
    ZStack(alignment: .bottom) {
      Theme.scrim.ignoresSafeArea()
      VStack(spacing: 10) {
        Text(title)
          .font(.baloo(26, .extraBold))
          .accessibilityAddTraits(.isHeader)
        Text(text)
          .font(.baloo(17))
        Button(buttonTitle, action: onDelete)
          .buttonStyle(PrimaryButtonStyle(destructive: true))
          .padding(.top, 6)
          .accessibilityIdentifier("confirm-delete")
        Button("Cancel", action: onCancel)
          .font(.baloo(19, .bold))
          .padding(8)
          .accessibilityIdentifier("confirm-cancel")
      }
      .foregroundStyle(Theme.navy)
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .padding(EdgeInsets(top: 22, leading: 20, bottom: 16, trailing: 20))
      .background(.white, in: RoundedRectangle(cornerRadius: 30))
      .padding(.horizontal, 12)
    }
  }
}
