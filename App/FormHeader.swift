import SwiftUI

/// The head of a form: "Cancel" on the left and the title in the middle, or only the title.
struct FormHeader: View {
  let title: String
  /// "Cancel". `nil` shows only the title, as "Add your child" does.
  let onCancel: (() -> Void)?

  var body: some View {
    HStack(spacing: 12) {
      if let onCancel {
        Button("Cancel", action: onCancel)
          .font(.baloo(19, .bold))
          .frame(minWidth: 64, alignment: .leading)
          .accessibilityIdentifier("cancel")
        titleText
        Color.clear.frame(width: 64, height: 1)
      } else {
        titleText
      }
    }
    .frame(minHeight: 44)
  }

  private var titleText: some View {
    Text(title)
      .font(.baloo(30, .extraBold))
      .frame(maxWidth: .infinity)
      .multilineTextAlignment(.center)
      .accessibilityAddTraits(.isHeader)
  }
}
