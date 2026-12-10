import Core
import Foundation
import Testing

@Suite struct ChildTests {
  @Test func initialIsTheFirstLetterInUpperCase() {
    #expect(child("mila").initial == "M")
  }

  private func child(_ name: String) -> Child {
    Child(id: UUID(), name: name, birthDate: day(2025, 3, 12), photo: nil)
  }
}
