import SwiftUI

/// The static weights of Baloo 2 that the app bundles, made from `design/fonts/baloo2-latin.woff2`.
enum Baloo: String {
  case semiBold = "Baloo2-SemiBold"
  case bold = "Baloo2-Bold"
  case extraBold = "Baloo2-ExtraBold"
}

extension Font {
  static func baloo(_ size: CGFloat, _ weight: Baloo = .semiBold) -> Font {
    .custom(weight.rawValue, size: size)
  }
}
