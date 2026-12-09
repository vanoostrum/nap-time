import Core
import SwiftUI
import UIKit

/// A child's picture: the photo, or the first letter of the name on the child's colour.
struct ChildPicture: View {
  let child: Child?
  let index: Int
  let letterSize: CGFloat
  var sky = SkyPhase.day

  var body: some View {
    ZStack {
      Circle().fill(Theme.avatarColor(at: index, sky: sky))
      if let photo = child?.photo, let image = UIImage(data: photo) {
        Image(uiImage: image)
          .resizable()
          .scaledToFill()
      } else {
        Text(child?.initial ?? "")
          .font(.baloo(letterSize, .extraBold))
          .foregroundStyle(sky == .night ? Theme.cream : Theme.navy)
      }
    }
    .clipShape(Circle())
  }
}
