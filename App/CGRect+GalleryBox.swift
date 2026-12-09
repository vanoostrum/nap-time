import CoreGraphics

extension CGRect {
  /// The point at `x`, `y` of the 24 × 24 box of a gallery icon, scaled to the width of this rectangle.
  func galleryPoint(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
    let scale = width / 24
    return CGPoint(x: minX + x * scale, y: minY + y * scale)
  }
}
