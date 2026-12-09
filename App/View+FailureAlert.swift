import Core
import SwiftUI

extension View {
  /// The system alert of a failed action: its title, its message, and "OK", which sets `failure` to `nil`.
  func failureAlert(_ failure: Binding<FailedAction?>) -> some View {
    alert(
      failure.wrappedValue?.title ?? "",
      isPresented: Binding(get: { failure.wrappedValue != nil }, set: { if !$0 { failure.wrappedValue = nil } }),
      presenting: failure.wrappedValue
    ) { _ in
      Button("OK", role: .cancel) {}
    } message: { failure in
      Text(failure.message)
    }
  }
}
