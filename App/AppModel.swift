import AppIntents
import Core
import NapTimeStore
import OSLog
import Observation
import UIKit

/// The one owner of the family store. `NapTimeApp` creates it at launch, outside a view, so a background launch has the
/// store too.
///
/// It loads the store, holds the selected child and the tab, creates the sleep timer controller and the nudge
/// scheduler, runs their triggers, and registers the store for `EndSleepIntent`. `NapTimeApp` creates it, and
/// `RootView` reads it through the environment.
@MainActor @Observable
final class AppModel {
  enum Phase {
    case loading
    case failed
    case ready(FamilyStore)
  }

  private(set) var phase = Phase.loading
  /// The child chosen on this phone. `SelectedChild` decides which child the home screen shows.
  private(set) var selectedID: Child.ID?
  var tab = AppTab.today
  /// The app accepted a share, and the partner has not tapped "Start" yet. Held in memory only.
  var pendingJoin = false
  private(set) var mode = AppMode.normal

  @ObservationIgnored private var load: Task<FamilyStore?, Never>?
  @ObservationIgnored private(set) var sleepTimers: SleepTimerController?
  @ObservationIgnored private(set) var nudges: NudgeScheduler?
  /// Runs the triggers when the app becomes active, in the normal mode.
  @ObservationIgnored private var activations: Task<Void, Never>?
  /// `--init-cloudkit-schema` was given in normal mode. Only a Debug build acts on it.
  @ObservationIgnored private var initializesCloudKitSchema = false

  private static let logger = Logger(subsystem: "nl.clearblocks.naptime", category: "FamilyStore")
  private static let selectedChildKey = "selectedChildID"

  /// Starts the load of the family store once, at launch.
  func launch(_ mode: AppMode, initializesCloudKitSchema: Bool = false) {
    guard load == nil else { return }
    self.mode = mode
    self.initializesCloudKitSchema = initializesCloudKitSchema
    // Here, not after the load, so the tap on a nudge that launched the app reaches its delegate.
    nudges = NudgeScheduler(mode: mode) { [weak self] childID in
      self?.select(childID)
      self?.tab = .today
    }
    AppDependencyManager.shared.add(dependency: FamilyStoreAccess { await self.loadedStore() })
    load = Task { await loadStore() }
  }

  /// The family store once it has loaded, or `nil` when it did not load.
  func loadedStore() async -> FamilyStore? {
    await load?.value
  }

  func select(_ id: Child.ID) {
    selectedID = id
    // Test mode does not read or write user defaults, so every run starts the same.
    if mode == .normal {
      UserDefaults.standard.set(id.uuidString, forKey: Self.selectedChildKey)
    }
  }

  /// Loads the family store. In test mode the store adds the children and the sleeps of the seed first.
  /// On failure, it logs the error and keeps the home screen with the sky.
  private func loadStore() async -> FamilyStore? {
    do {
      let groupURL = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: FamilyStore.appGroupIdentifier)
      let store = try await FamilyStore.load(
        mode, appGroupContainerURL: groupURL, seedPhoto: { $0.drawsPhoto ? SeedPhoto.pngData() : nil })
      if case .test(let environment) = mode {
        pendingJoin = environment.seed.startsWithPendingJoin
      } else {
        selectedID = UserDefaults.standard.string(forKey: Self.selectedChildKey).flatMap(UUID.init(uuidString:))
      }
      let timers = SleepTimerController(store: store, mode: mode)
      sleepTimers = timers
      nudges?.store = store
      // One closure for every save and every change of `sharing`: it reconciles the sleep timers and plans the nudges.
      store.onSave = { [weak self] in self?.storeChanged() }
      storeChanged()
      observeActivations()
      phase = .ready(store)
      #if DEBUG
        if initializesCloudKitSchema, mode == .normal {
          Task(priority: .utility) { await CloudKitSchemaRun.fill(store) }
        }
      #endif
      return store
    } catch is CancellationError {
      return nil
    } catch {
      Self.logger.failure("The family store did not load", error: error)
      phase = .failed
      return nil
    }
  }

  /// The timers and the nudges follow the store.
  private func storeChanged() {
    sleepTimers?.reconcile()
    nudges?.plan()
  }

  /// In the normal mode: when the app becomes active. After a remote change, the store calls `onSave`.
  /// Test mode has no timers and no nudges, so it observes nothing.
  private func observeActivations() {
    guard mode == .normal else { return }
    activations = Task { [weak self] in
      for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification) {
        self?.storeChanged()
      }
    }
  }
}
