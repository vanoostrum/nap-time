import Core
import Foundation
import Testing

@Suite struct ChildTests {
  @Test func initialIsTheFirstLetterInUpperCase() {
    #expect(Child(id: UUID(), name: "mila", birthDate: day(2025, 3, 12), photo: nil).initial == "M")
  }

}
