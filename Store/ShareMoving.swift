import CloudKit
import CoreData
import Foundation

/// The sharing seam of `FamilyStore` in the normal mode: whether this phone owns the family share, whether an object
/// is in it, and moving objects into it. Test mode has no seam. The store tests use their own fake,
/// `RecordingShareMoving`, as the **Test seam** rule in `CLAUDE.md` allows.
@MainActor
protocol ShareMoving: AnyObject {
  /// This phone owns a family share.
  var hasShare: Bool { get throws }
  func isInShare(_ object: NSManagedObject) throws -> Bool
  func moveIntoShare(_ objects: [NSManagedObject]) async throws
}

/// The normal mode: the family share of `NSPersistentCloudKitContainer` in the private store.
@MainActor
final class CloudKitShareMoving: ShareMoving {
  private let container: NSPersistentCloudKitContainer
  private let privateStore: NSPersistentStore

  init(container: NSPersistentCloudKitContainer, privateStore: NSPersistentStore) {
    self.container = container
    self.privateStore = privateStore
  }

  var hasShare: Bool {
    get throws { try !container.fetchShares(in: privateStore).isEmpty }
  }

  func isInShare(_ object: NSManagedObject) throws -> Bool {
    try !container.fetchShares(matching: [object.objectID]).isEmpty
  }

  func moveIntoShare(_ objects: [NSManagedObject]) async throws {
    guard let share = try container.fetchShares(in: privateStore).first else { return }
    _ = try await container.share(objects, to: share)
  }
}
