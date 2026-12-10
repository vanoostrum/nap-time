import CoreData
import Foundation

@testable import NapTimeStore

/// A sharing seam that records the moved ids and can fail. It starts with no share.
@MainActor
final class RecordingShareMoving: ShareMoving {
  /// A read of the share.
  enum Read {
    case hasShare
    case isInShare
  }

  var ownsShare = false
  /// The read that throws once, the next time it runs.
  var failingRead: Read?
  private(set) var attempts = 0
  private(set) var moved: [UUID] = []
  private var inShare: Set<UUID> = []
  private var failures: Int

  init(failures: Int) {
    self.failures = failures
  }

  struct NoConnection: Error {}

  var hasShare: Bool {
    get throws {
      try read(.hasShare)
      return ownsShare
    }
  }

  func isInShare(_ object: NSManagedObject) throws -> Bool {
    try read(.isInShare)
    guard let id = object.value(forKey: "identifier") as? UUID else { return true }
    return inShare.contains(id)
  }

  func moveIntoShare(_ objects: [NSManagedObject]) async throws {
    attempts += 1
    if failures > 0 {
      failures -= 1
      throw NoConnection()
    }
    let ids = objects.compactMap { $0.value(forKey: "identifier") as? UUID }
    moved += ids
    inShare.formUnion(ids)
  }

  /// The phone owns a share, and every child and sleep of the store is in it, as after the seed of a share.
  func share(everythingIn store: FamilyStore) {
    inShare.formUnion(store.children.map(\.id) + store.sleeps.map(\.id))
    ownsShare = true
  }

  private func read(_ read: Read) throws {
    guard failingRead == read else { return }
    failingRead = nil
    throw NoConnection()
  }
}
