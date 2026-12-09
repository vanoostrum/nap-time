import SwiftUI

/// The gallery's chevron, in a 24 × 24 box: "M15 6l-6 6 6 6" when it points left, or its mirror "M9 6l6 6-6 6".
struct Chevron: Shape {
  let pointsLeft: Bool

  func path(in rect: CGRect) -> Path {
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
      rect.galleryPoint(pointsLeft ? x : 24 - x, y)
    }
    var path = Path()
    path.move(to: point(15, 6))
    path.addLine(to: point(9, 12))
    path.addLine(to: point(15, 18))
    return path
  }
}
