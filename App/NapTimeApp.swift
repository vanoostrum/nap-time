import Core
import SwiftUI
import UIKit

@main
struct NapTimeApp: App {
  /// Gives the scenes the scene delegate that receives opened invites.
  @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
  private let mode: AppMode
  @State private var model: AppModel

  init() {
    let arguments = ProcessInfo.processInfo.arguments
    do {
      mode = try LaunchArguments.parse(arguments)
    } catch {
      // A bad launch argument would give wrong screenshots, so stop with the reason.
      fatalError(String(describing: error))
    }
    // Test mode turns off animations: UIKit ones (sheets, pickers, the keyboard) here,
    // and SwiftUI ones with the transaction below. Normal mode keeps them.
    if !mode.areAnimationsEnabled {
      UIView.setAnimationsEnabled(false)
    }
    // The store, the sleep timers, and "Awake" start here, outside a view, so a background launch has them too.
    // `RootView` gets the model through the environment.
    let model = AppModel()
    model.launch(mode, initializesCloudKitSchema: LaunchArguments.initializesCloudKitSchema(arguments))
    _model = State(initialValue: model)
  }

  var body: some Scene {
    WindowGroup {
      let animationsEnabled = mode.areAnimationsEnabled
      RootView(mode: mode)
        .environment(model)
        .environment(OpenedInvites.shared)
        .transaction { transaction in
          if !animationsEnabled {
            transaction.disablesAnimations = true
            transaction.animation = nil
          }
        }
    }
  }
}
