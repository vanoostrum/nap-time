import Core
import Foundation

/// The family store could not be set up, or could not take a change.
public enum FamilyStoreError: Error, Equatable, CustomStringConvertible {
  /// The app found no container for the App Group, for example in an unsigned build.
  case noAppGroupContainer(groupIdentifier: String)
  /// The Core Data model is missing from the `NapTimeStore` bundle.
  case modelNotFound
  /// The photo data is not an image that the store can read.
  case unreadablePhoto
  /// No child has this id.
  case childNotFound
  /// The Core save rule refuses the sleep for this reason.
  case sleepRefused(SleepProblem)
  /// A store of the container did not load.
  case storeNotLoaded
  /// Sharing needs CloudKit, which test mode does not use.
  case sharingNeedsCloudKit
  /// The family has no share, and this phone cannot make one.
  case noShare
  /// Test mode runs with `--fail-writes`, so each write after the seed throws.
  case writeFailedInTestMode

  public var description: String {
    switch self {
    case .noAppGroupContainer(let groupIdentifier):
      "No App Group container for \(groupIdentifier)"
    case .modelNotFound:
      "The NapTime Core Data model is missing from the NapTimeStore bundle"
    case .unreadablePhoto:
      "The photo is not an image that Nap Time can read"
    case .childNotFound:
      "The child is not in the family store"
    case .sleepRefused(let problem):
      "The sleep cannot be saved: \(problem)"
    case .storeNotLoaded:
      "A store of the family store did not load"
    case .sharingNeedsCloudKit:
      "Sharing needs iCloud, which test mode does not use"
    case .noShare:
      "The family has no share"
    case .writeFailedInTestMode:
      "Test mode runs with --fail-writes"
    }
  }
}
