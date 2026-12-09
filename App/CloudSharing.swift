import CloudKit
import Core
import NapTimeStore
import OSLog
import UIKit

/// Shows the iCloud sharing sheet (`UICloudSharingController`) for the family share, to invite the partner or to
/// manage sharing. It is system UI, so it is presented from UIKit over the screen on top.
@MainActor
final class CloudSharing: NSObject {
  /// The store of the open sheet. The sheet is modal, so there is one at a time.
  private var store: FamilyStore?
  /// The open sheet, while iOS shows it.
  private weak var sheet: UICloudSharingController?
  /// Gets each failure after the sheet has closed: iOS presents an alert only from the top screen.
  private var onFailure: (FailedAction) -> Void = { _ in }
  /// A failure that came while the sheet showed. Settings gets it when the sheet has closed.
  private var heldFailure: FailedAction?
  private static let logger = Logger(subsystem: "nl.clearblocks.naptime", category: "CloudSharing")

  /// Opens the sheet for a private, read-write share titled "Nap Time family". `onFailure` gets each failed save of
  /// the share and each failed stop of sharing, after the sheet has closed.
  func present(_ share: CKShare, store: FamilyStore, onFailure: @escaping (FailedAction) -> Void) {
    self.store = store
    self.onFailure = onFailure
    heldFailure = nil
    let controller = UICloudSharingController(
      share: share, container: CKContainer(identifier: FamilyStore.cloudKitContainerIdentifier))
    controller.availablePermissions = [.allowPrivate, .allowReadWrite]
    controller.delegate = self
    controller.presentationController?.delegate = self
    sheet = controller
    topViewController()?.present(controller, animated: true)
  }

  private func topViewController() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    var top = scene?.keyWindow?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }

  /// Settings shows the new sharing state.
  private func refresh() {
    guard let store else { return }
    Task { await store.refresh() }
  }

  /// Hands `failure` to Settings at once when the sheet has closed. While the sheet shows, it holds the failure
  /// until the sheet has closed. The sheet can also close itself, as after "Stop sharing" or "Remove me", and then
  /// iOS does not tell the presentation controller's delegate, so this waits for the end of the dismissal too.
  private func report(_ failure: FailedAction) {
    guard let sheet, sheet.presentingViewController != nil else { return onFailure(failure) }
    heldFailure = failure
    Task {
      while sheet.presentingViewController != nil {
        do {
          try await Task.sleep(for: .milliseconds(300))
        } catch is CancellationError {
          return
        } catch {
          Self.logger.failure("Waiting for the sharing sheet to close failed", error: error)
          return
        }
      }
      handOverHeldFailure()
    }
  }

  private func handOverHeldFailure() {
    guard let failure = heldFailure else { return }
    heldFailure = nil
    onFailure(failure)
  }
}

extension CloudSharing: UICloudSharingControllerDelegate {
  func itemTitle(for csc: UICloudSharingController) -> String? {
    FamilyStore.shareTitle
  }

  func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: any Error) {
    Self.logger.failure("The sharing sheet failed", error: error)
    report(.saveSharing)
    refresh()
  }

  func cloudSharingControllerDidSaveShare(_ csc: UICloudSharingController) {
    guard let store, let share = csc.share else { return refresh() }
    Task {
      do {
        try await store.persistUpdatedShare(share)
      } catch is CancellationError {
        return
      } catch {
        Self.logger.failure("Saving the share failed", error: error)
        report(.saveSharing)
      }
    }
  }

  func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {
    guard let store else { return }
    // Read before the call, which changes `sharing`: a joined phone leaves the family, the owner stops sharing.
    let failure = FailedAction.didStopSharing(sharing: store.sharing)
    Task {
      do {
        try await store.didStopSharing()
      } catch is CancellationError {
        return
      } catch {
        Self.logger.failure("Leaving the family failed", error: error)
        report(failure)
      }
    }
  }
}

extension CloudSharing: UIAdaptivePresentationControllerDelegate {
  /// The sheet closed: Settings shows the new sharing state, and gets the held failure, if there is one.
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    handOverHeldFailure()
    refresh()
  }
}
