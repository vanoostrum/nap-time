import CloudKit
import Core
import CoreData
import Foundation
import OSLog
import Observation
import Synchronization

/// The family store: Core Data with `NSPersistentCloudKitContainer`, in the App Group container.
///
/// It loads two stores (ADR 0005): the private store, and the shared store that holds the family of someone else
/// after this phone joined it. A new child goes into the family: on the owner's phone into the family share, on the
/// partner's phone into the shared store. A sleep goes into the store of its child. The children that the partner
/// added before joining stay in the private store, only on this phone.
///
/// The app looks up the App Group container URL and passes it in, so this type needs no entitlements.
@MainActor @Observable
public final class FamilyStore {
  public nonisolated static let appGroupIdentifier = "group.nl.clearblocks.naptime"
  public nonisolated static let cloudKitContainerIdentifier = "iCloud.nl.clearblocks.naptime"
  nonisolated static let modelName = "NapTime"
  nonisolated static let storeFileName = "NapTime.sqlite"
  nonisolated static let sharedStoreFileName = "NapTime-shared.sqlite"
  /// The title of the family share in the iCloud sharing sheet.
  public nonisolated static let shareTitle = "Nap Time family"

  /// The children: the family children first, in the order they were added, then the children only on this phone,
  /// in the order they were added.
  public private(set) var children: [Child] = []

  /// The sleeps of all children, newest first.
  public private(set) var sleeps: [Sleep] = []

  /// How this phone shares the family. In test mode, the seed sets it.
  public internal(set) var sharing = FamilySharing.notShared

  /// The ids of the children in the private store while the phone is `joined`: they are only on this phone.
  /// On any other phone it is empty.
  public private(set) var onlyOnThisPhone: Set<Child.ID> = []

  /// The children in the shared store, in the order they were added: the family that this phone joined.
  public private(set) var sharedStoreChildren: [Child] = []

  /// Runs after each change of the store: each save of a child or a sleep (also the merge save), each move into the
  /// share, the writes after `acceptShare(_:)`, each change of `sharing`, and the end of the store-change work after
  /// each remote change. The app sets it once, to reconcile the sleep timers and to plan the nudges.
  @ObservationIgnored public var onSave: (() -> Void)?

  let container: NSPersistentCloudKitContainer
  let privateStore: NSPersistentStore
  let sharedStore: NSPersistentStore
  let mode: AppMode

  /// The app clock: the real time in the normal mode, `TestEnvironment.now` in test mode.
  @ObservationIgnored private let now: () -> Date
  /// The sharing seam: `CloudKitShareMoving` in the normal mode, none in test mode.
  @ObservationIgnored let shareMoving: (any ShareMoving)?
  /// The latest run of `processStoreChange`. Each run waits for the run before it.
  @ObservationIgnored private var run: Task<Void, Never>?
  @ObservationIgnored private var observers: [any NSObjectProtocol] = []
  /// Test mode with `--fail-writes`, after the seed has loaded: each write throws.
  @ObservationIgnored private var failsWrites = false

  private init(
    container: NSPersistentCloudKitContainer, privateStore: NSPersistentStore, sharedStore: NSPersistentStore,
    mode: AppMode, shareMoving: (any ShareMoving)?
  ) {
    self.container = container
    self.privateStore = privateStore
    self.sharedStore = sharedStore
    self.mode = mode
    self.shareMoving = shareMoving
    if case .test(let environment) = mode {
      let now = environment.now
      self.now = { now }
    } else {
      self.now = { Date() }
    }
  }

  /// The store descriptions for a mode: the private store first, then the shared store.
  ///
  /// - Test mode: two in-memory stores with no CloudKit options.
  /// - The normal mode: `NapTime.sqlite` and `NapTime-shared.sqlite` under `appGroupContainerURL`, synced to the
  ///   CloudKit container, the second with `databaseScope = .shared`. Both track history and post remote changes.
  ///   Throws `FamilyStoreError.noAppGroupContainer` when the URL is `nil`.
  nonisolated static func storeDescriptions(
    for mode: AppMode,
    appGroupContainerURL: URL?
  ) throws(FamilyStoreError) -> [NSPersistentStoreDescription] {
    if mode.usesInMemoryStore {
      return [storeFileName, sharedStoreFileName].map { name in
        // In-memory stores never touch the file, but each store needs its own URL.
        let description = NSPersistentStoreDescription(url: URL(filePath: "/dev/null").appending(path: name))
        description.type = NSInMemoryStoreType
        description.cloudKitContainerOptions = nil
        return description
      }
    }
    guard let appGroupContainerURL else {
      throw .noAppGroupContainer(groupIdentifier: appGroupIdentifier)
    }
    let directory = appGroupContainerURL.appending(path: "Library/Application Support", directoryHint: .isDirectory)
    return [(storeFileName, CKDatabase.Scope.private), (sharedStoreFileName, .shared)].map { name, scope in
      let description = NSPersistentStoreDescription(url: directory.appending(path: name, directoryHint: .notDirectory))
      description.type = NSSQLiteStoreType
      description.shouldAddStoreAsynchronously = true
      description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
      description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
      if mode.isCloudKitEnabled {
        let options = NSPersistentCloudKitContainerOptions(containerIdentifier: cloudKitContainerIdentifier)
        options.databaseScope = scope
        description.cloudKitContainerOptions = options
      }
      return description
    }
  }

  /// Loads the family store for a mode. In test mode it adds the children and sleeps of the seed, with the photo
  /// that `seedPhoto` gives, and takes `FamilySharing` from the seed. It then merges overlapping sleeps and moves
  /// the family into the share, as on every store change.
  public static func load(
    _ mode: AppMode, appGroupContainerURL: URL? = nil, seedPhoto: (SeedChild) -> Data? = { _ in nil }
  ) async throws -> FamilyStore {
    try await load(mode, appGroupContainerURL: appGroupContainerURL, seedPhoto: seedPhoto, shareMoving: nil)
  }

  /// `load`, with a sharing seam for the store tests. `nil` uses `CloudKitShareMoving` in the normal mode and no seam
  /// in test mode.
  static func load(
    _ mode: AppMode, appGroupContainerURL: URL?, seedPhoto: (SeedChild) -> Data?, shareMoving: (any ShareMoving)?
  ) async throws -> FamilyStore {
    guard let model = managedObjectModel else { throw FamilyStoreError.modelNotFound }
    let descriptions = try storeDescriptions(for: mode, appGroupContainerURL: appGroupContainerURL)
    let container = NSPersistentCloudKitContainer(name: modelName, managedObjectModel: model)
    container.persistentStoreDescriptions = descriptions
    for description in descriptions where description.type == NSSQLiteStoreType {
      if let directory = description.url?.deletingLastPathComponent() {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      }
    }
    try await loadStores(of: container, count: descriptions.count)
    let coordinator = container.persistentStoreCoordinator
    guard let privateURL = descriptions[0].url, let sharedURL = descriptions[1].url,
      let privateStore = coordinator.persistentStore(for: privateURL),
      let sharedStore = coordinator.persistentStore(for: sharedURL)
    else { throw FamilyStoreError.storeNotLoaded }
    container.viewContext.automaticallyMergesChangesFromParent = true
    container.viewContext.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump

    let seam =
      shareMoving
      ?? (mode.isCloudKitEnabled ? CloudKitShareMoving(container: container, privateStore: privateStore) : nil)
    let store = FamilyStore(
      container: container, privateStore: privateStore, sharedStore: sharedStore, mode: mode, shareMoving: seam)
    if case .test(let environment) = mode {
      store.sharing = environment.seed.sharing
      try await store.add(environment.seed, photo: seedPhoto)
    } else {
      store.observeChanges()
    }
    await store.processStoreChange()
    if case .test(let environment) = mode {
      store.failsWrites = environment.failsWrites
    }
    return store
  }

  /// Loads every store of the container. `loadPersistentStores` calls back once per store.
  private static func loadStores(of container: NSPersistentCloudKitContainer, count: Int) async throws {
    let calls = LoadCalls(count: count)
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
      container.loadPersistentStores { _, error in
        switch calls.record(error) {
        case .wait: break
        case .done(nil): continuation.resume()
        case .done(let error?): continuation.resume(throwing: error)
        }
      }
    }
  }

  /// Adds a child at the end of the family children. The photo follows `ChildPhoto`.
  ///
  /// On a phone that joined a family, the child goes into the shared store. Else it goes into the private store,
  /// and on the owner's phone the next store change moves it into the family share.
  @discardableResult
  public func add(name: String, birthDate: BirthDate, photo: Data?) async throws -> Child {
    let stored = try await Self.prepared(photo)
    let id = UUID()
    try insertChild(
      id: id, name: name, birthDate: birthDate, photo: stored, addedAt: try nextAddedAt(),
      into: sharing.isJoined ? sharedStore : privateStore)
    try save()
    return Child(id: id, name: name, birthDate: birthDate, photo: stored)
  }

  /// The `addedAt` of a new child: the app clock's now, but at least 1 ms after the newest child of both stores. So a
  /// new child is listed last, also when the clock stands still in test mode, or when the newest child came from a
  /// phone whose clock runs ahead.
  private func nextAddedAt() throws -> Date {
    let request = NSFetchRequest<NSManagedObject>(entityName: Key.entity)
    request.sortDescriptors = [NSSortDescriptor(key: Key.addedAt, ascending: false)]
    request.fetchLimit = 1
    guard let newest = try context.fetch(request).first?.value(forKey: Key.addedAt) as? Date else { return now() }
    return max(now(), newest.addingTimeInterval(0.001))
  }

  /// Changes a child's name and birthdate. A new photo replaces the old one; `nil` keeps the old one.
  public func update(_ id: Child.ID, name: String, birthDate: BirthDate, newPhoto: Data?) async throws {
    let stored = try await Self.prepared(newPhoto)
    let object = try childObject(id)
    write(name: name, birthDate: birthDate, to: object)
    if let stored { object.setValue(stored, forKey: Key.photo) }
    try save()
  }

  /// Deletes a child and all of the child's sleeps.
  public func delete(_ id: Child.ID) throws {
    context.delete(try childObject(id))
    try save()
  }

  // MARK: Sleeps

  /// The sleeps of the child with this id, newest first.
  public func sleeps(of childID: Child.ID) -> [Sleep] {
    sleeps.filter { $0.childID == childID }
  }

  /// Starts a running sleep for a child, in the store of the child. Does nothing when that child already has a
  /// running sleep, so a double tap makes one sleep.
  public func startSleep(childID: Child.ID, at start: Date, kind: SleepKind) throws {
    let child = try childObject(childID)
    guard try runningSleepObject(of: childID) == nil else { return }
    try insertSleep(id: UUID(), child: child, start: start, end: nil, kind: kind)
    try save()
  }

  /// Ends a child's running sleep. A sleep shorter than `Sleep.shortest` is deleted instead.
  /// Does nothing when no sleep runs.
  public func endSleep(childID: Child.ID, at end: Date) throws {
    guard let object = try runningSleepObject(of: childID) else { return }
    let start = object.value(forKey: SleepKey.start) as? Date ?? end
    if end.timeIntervalSince(start) < Sleep.shortest {
      context.delete(object)
    } else {
      object.setValue(end, forKey: SleepKey.end)
    }
    try save()
  }

  /// Adds a new sleep in the store of its child, or replaces the sleep with the same id in the store that holds it.
  /// Throws `FamilyStoreError.sleepRefused`, and saves nothing, when the Core save rule finds a problem at the app
  /// clock's now.
  public func saveSleep(_ sleep: Sleep) throws {
    if let problem = SleepSaveRule.problem(of: sleep, among: sleeps(of: sleep.childID), now: now()) {
      throw FamilyStoreError.sleepRefused(problem)
    }
    if let saved = try sleepObject(sleep.id) {
      Self.write(start: sleep.start, end: sleep.end, kind: sleep.kind, to: saved)
    } else {
      try insertSleep(
        id: sleep.id, child: try childObject(sleep.childID), start: sleep.start, end: sleep.end, kind: sleep.kind)
    }
    try save()
  }

  /// Deletes the sleep with this id from the store that holds it. Does nothing for an unknown id.
  public func deleteSleep(id: Sleep.ID) throws {
    guard let object = try sleepObject(id) else { return }
    context.delete(object)
    try save()
  }

  /// The sleep is in the private store while the phone is `joined`, so it is only on this phone.
  func isOnlyOnThisPhone(sleepID: Sleep.ID) throws -> Bool {
    guard sharing.isJoined, let object = try sleepObject(sleepID) else { return false }
    return object.objectID.persistentStore == privateStore
  }

  // MARK: Store changes

  /// Updates `sharing`, the merge of overlapping sleeps, and the moves into the share, as on a store change.
  /// The app calls it when the iCloud sharing sheet closes.
  public func refresh() async {
    await processStoreChange()
  }

  /// Runs the work of a store change and waits for it: `sharing` in the normal mode, the merge of overlapping
  /// sleeps, then the moves into the share. A store change is each save of the view context, and each
  /// `NSPersistentStoreRemoteChange` in the normal mode. In-memory stores post no remote change, so the store tests
  /// call `processStoreChange()` for a local change and `processRemoteChange()` for a remote one.
  func processStoreChange() async {
    storeChanged()
    await run?.value
  }

  /// A remote change, such as a change from the other phone: the work of a store change, then `onSave`, so the app
  /// follows the new data.
  func processRemoteChange() async {
    await processStoreChange()
    onSave?()
  }

  /// Starts the work of a store change after the run before it.
  private func storeChanged() {
    let previous = run
    run = Task { [weak self] in
      await previous?.value
      await self?.runStoreChange()
    }
  }

  private func runStoreChange() async {
    if mode.isCloudKitEnabled {
      await refreshSharing()
    }
    reload()
    mergeOverlappingSleeps()
    await moveIntoShare()
  }

  /// Merges the overlapping sleeps of each child with the Core rule, in one context save. The merge does not use
  /// `saveSleep` or its save rule, so a merged sleep can be longer than 24 hours.
  private func mergeOverlappingSleeps() {
    let merges = SleepMerge.merges(of: sleeps)
    guard !merges.isEmpty else { return }
    do {
      for merge in merges {
        guard let kept = try sleepObject(merge.kept.id) else { continue }
        Self.write(start: merge.kept.start, end: merge.kept.end, kind: merge.kept.kind, to: kept)
        for id in merge.deleted {
          if let object = try sleepObject(id) { context.delete(object) }
        }
      }
      try save()
    } catch {
      context.rollback()
      Self.logger.failure("Merging sleeps failed", error: error)
    }
  }

  /// In the normal mode, a remote change and an iCloud account change are store changes too.
  private func observeChanges() {
    let center = NotificationCenter.default
    observers.append(
      center.addObserver(
        forName: .NSPersistentStoreRemoteChange, object: container.persistentStoreCoordinator, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          Task { await self.processRemoteChange() }
        }
      })
    observers.append(
      center.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.storeChanged() }
      })
  }

  #if DEBUG
    /// Fills the development CloudKit schema from the model, off the main actor (ADR 0011). One call covers the
    /// private and the shared store: record types belong to the container. A Release build has no code for it.
    public func initializeCloudKitSchema() async throws {
      // NSPersistentCloudKitContainer has no Sendable annotation. The schema call reads only its model and options.
      nonisolated(unsafe) let container = container
      try await Self.initializeCloudKitSchema(of: container)
    }

    @concurrent
    private nonisolated static func initializeCloudKitSchema(of container: NSPersistentCloudKitContainer) async throws {
      try container.initializeCloudKitSchema(options: [])
    }
  #endif

  // MARK: Test seams

  /// Writes a sleep as a CloudKit import does: on a background context, into the store of its child. It is not a
  /// store change: it skips the save rule of `saveSleep`.
  func insertAsIfSynced(_ sleep: Sleep) throws {
    let childID = try childObject(sleep.childID).objectID
    let background = container.newBackgroundContext()
    try background.performAndWait {
      let child = try background.existingObject(with: childID)
      let object = NSEntityDescription.insertNewObject(forEntityName: SleepKey.entity, into: background)
      if let store = childID.persistentStore { background.assign(object, to: store) }
      object.setValue(sleep.id, forKey: Key.identifier)
      Self.write(start: sleep.start, end: sleep.end, kind: sleep.kind, to: object)
      object.setValue(child, forKey: SleepKey.child)
      try background.save()
    }
  }

  /// Adds the children and sleeps of a seed with no rules, so a seed can hold overlapping sleeps. On a `joined`
  /// phone the family children go into the shared store.
  private func add(_ seed: Seed, photo: (SeedChild) -> Data?) async throws {
    let start = Date(timeIntervalSince1970: 0)
    var objects: [NSManagedObject] = []
    var stores: [NSPersistentStore] = []
    for (index, child) in seed.children.enumerated() {
      let stored = try await Self.prepared(photo(child))
      let store = sharing.isJoined && !child.onlyOnThisPhone ? sharedStore : privateStore
      stores.append(store)
      objects.append(
        try insertChild(
          id: UUID(), name: child.name, birthDate: child.birthDate, photo: stored,
          addedAt: start.addingTimeInterval(TimeInterval(index)), into: store))
    }
    for sleep in seed.sleeps {
      try insertSleep(
        id: UUID(), child: objects[sleep.childIndex], in: stores[sleep.childIndex], start: sleep.start,
        end: sleep.end, kind: sleep.kind)
    }
    if context.hasChanges { try context.save() }
    reload()
  }

  // MARK: Private

  static let logger = Logger(subsystem: "nl.clearblocks.naptime", category: "FamilyStore")

  private var context: NSManagedObjectContext { container.viewContext }

  private static func prepared(_ photo: Data?) async throws -> Data? {
    guard let photo else { return nil }
    return try await ChildPhoto.prepared(photo)
  }

  private func entity(_ name: String) throws -> NSEntityDescription {
    guard let entity = container.managedObjectModel.entitiesByName[name] else {
      throw FamilyStoreError.modelNotFound
    }
    return entity
  }

  @discardableResult
  private func insertChild(
    id: UUID, name: String, birthDate: BirthDate, photo: Data?, addedAt: Date, into store: NSPersistentStore
  ) throws -> NSManagedObject {
    let object = NSManagedObject(entity: try entity(Key.entity), insertInto: context)
    context.assign(object, to: store)
    object.setValue(id, forKey: Key.identifier)
    object.setValue(addedAt, forKey: Key.addedAt)
    write(name: name, birthDate: birthDate, to: object)
    if let photo { object.setValue(photo, forKey: Key.photo) }
    return object
  }

  /// Inserts a sleep into the store of its child: a relationship cannot cross stores. `store` is the store of an
  /// unsaved child; a saved child gives its own store.
  private func insertSleep(
    id: UUID, child: NSManagedObject, in store: NSPersistentStore? = nil, start: Date, end: Date?, kind: SleepKind
  ) throws {
    let object = NSManagedObject(entity: try entity(SleepKey.entity), insertInto: context)
    context.assign(object, to: store ?? child.objectID.persistentStore ?? privateStore)
    object.setValue(id, forKey: Key.identifier)
    Self.write(start: start, end: end, kind: kind, to: object)
    object.setValue(child, forKey: SleepKey.child)
  }

  func fetchObjects(_ entity: String, in store: NSPersistentStore) throws -> [NSManagedObject] {
    let request = NSFetchRequest<NSManagedObject>(entityName: entity)
    request.affectedStores = [store]
    return try context.fetch(request)
  }

  private func runningSleepObject(of childID: Child.ID) throws -> NSManagedObject? {
    let request = NSFetchRequest<NSManagedObject>(entityName: SleepKey.entity)
    request.predicate = NSPredicate(
      format: "%K.%K == %@ AND %K == nil", SleepKey.child, Key.identifier, childID as NSUUID, SleepKey.end)
    request.fetchLimit = 1
    return try context.fetch(request).first
  }

  private func sleepObject(_ id: Sleep.ID) throws -> NSManagedObject? {
    let request = NSFetchRequest<NSManagedObject>(entityName: SleepKey.entity)
    request.predicate = NSPredicate(format: "%K == %@", Key.identifier, id as NSUUID)
    request.fetchLimit = 1
    return try context.fetch(request).first
  }

  private func childObject(_ id: Child.ID) throws -> NSManagedObject {
    let request = NSFetchRequest<NSManagedObject>(entityName: Key.entity)
    request.predicate = NSPredicate(format: "%K == %@", Key.identifier, id as NSUUID)
    request.fetchLimit = 1
    guard let object = try context.fetch(request).first else { throw FamilyStoreError.childNotFound }
    return object
  }

  /// Throws `FamilyStoreError.writeFailedInTestMode` in test mode with `--fail-writes`, after the seed has loaded.
  func throwIfWritesFail() throws {
    if failsWrites { throw FamilyStoreError.writeFailedInTestMode }
  }

  /// Saves the view context. A save is a store change, and calls `onSave`. A save that throws rolls the view context
  /// back, so the failed change does not come back with the next save, and is not a store change.
  private func save() throws {
    if context.hasChanges {
      do {
        try throwIfWritesFail()
        try context.save()
      } catch {
        context.rollback()
        throw error
      }
    }
    reload()
    storeChanged()
    onSave?()
  }

  /// Reads the children and the sleeps again. A fetch that fails is logged, and the last good lists stay.
  func reload() {
    let request = NSFetchRequest<NSManagedObject>(entityName: Key.entity)
    request.sortDescriptors = [NSSortDescriptor(key: Key.addedAt, ascending: true)]
    let sleepRequest = NSFetchRequest<NSManagedObject>(entityName: SleepKey.entity)
    sleepRequest.sortDescriptors = [NSSortDescriptor(key: SleepKey.start, ascending: false)]
    let objects: [NSManagedObject]
    let sleepObjects: [NSManagedObject]
    do {
      objects = try context.fetch(request)
      sleepObjects = try context.fetch(sleepRequest)
    } catch {
      Self.logger.failure("Reading the family store failed", error: error)
      return
    }
    var family: [Child] = []
    var onlyHere: [Child] = []
    var inSharedStore: [Child] = []
    for object in objects {
      guard let child = Self.child(from: object) else { continue }
      let store = object.objectID.persistentStore
      if store == sharedStore { inSharedStore.append(child) }
      if sharing.isJoined && store == privateStore {
        onlyHere.append(child)
      } else {
        family.append(child)
      }
    }
    children = family + onlyHere
    onlyOnThisPhone = Set(onlyHere.map(\.id))
    sharedStoreChildren = inSharedStore
    sleeps = sleepObjects.compactMap(Self.sleep(from:))
  }

  /// The compiled model, loaded once from this framework's bundle.
  private static let managedObjectModel: NSManagedObjectModel? = {
    let bundle = Bundle(for: FamilyStore.self)
    guard let url = bundle.url(forResource: modelName, withExtension: "momd") else { return nil }
    return NSManagedObjectModel(contentsOf: url)
  }()
}

/// Counts the calls of `loadPersistentStores`, which calls back once per store, maybe on another thread.
private final class LoadCalls: Sendable {
  enum Result {
    case wait
    case done((any Error)?)
  }

  private struct State {
    var calls = 0
    var error: (any Error)?
  }

  private let count: Int
  private let state = Mutex(State())

  init(count: Int) {
    self.count = count
  }

  func record(_ error: (any Error)?) -> Result {
    state.withLock { state in
      state.calls += 1
      if state.error == nil { state.error = error }
      return state.calls == count ? .done(state.error) : .wait
    }
  }
}
