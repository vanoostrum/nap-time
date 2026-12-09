import SwiftUI

/// The sheet with a wheel date picker and "Done", in `calendar` with its time zone and locale.
struct WheelSheet<Content: View>: View {
  let calendar: Calendar
  let onDone: () -> Void
  let picker: Content

  init(calendar: Calendar, onDone: @escaping () -> Void, @ViewBuilder picker: () -> Content) {
    self.calendar = calendar
    self.onDone = onDone
    self.picker = picker()
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Spacer()
        Button("Done", action: onDone)
          .font(.baloo(19, .bold))
          .foregroundStyle(Theme.navy)
      }
      picker
        .datePickerStyle(.wheel)
        .labelsHidden()
    }
    .padding(20)
    .environment(\.calendar, calendar)
    .environment(\.timeZone, calendar.timeZone)
    .environment(\.locale, calendar.locale ?? Locale(identifier: "en_GB"))
    .presentationDetents([.height(320)])
  }
}
