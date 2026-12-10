import Core
import Foundation
import Testing

@Suite struct ChildNameTests {
  @Test func nameIsTrimmed() {
    #expect(ChildName.validated("  Mila \n") == "Mila")
  }

  @Test func emptyNameIsRefused() {
    #expect(ChildName.validated("") == nil)
    #expect(ChildName.validated("   ") == nil)
  }

  @Test func nameHoldsAtMost30Characters() {
    let thirty = "Maximiliana Rosalind Pepperpot"
    #expect(thirty.count == 30)
    #expect(ChildName.validated(thirty) == thirty)
    #expect(ChildName.validated(thirty + "s") == nil)
    #expect(ChildName.validated("  " + thirty + "  ") == thirty)
  }

  @Test func anEmptyNameHasAnEmptyInitial() {
    #expect(ChildName.initial(of: "noah") == "N")
    #expect(ChildName.initial(of: "") == "")
  }
}
