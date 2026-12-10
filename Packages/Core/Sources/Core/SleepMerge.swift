import Foundation

/// The rule that merges overlapping sleeps of one child, which two phones can log before they sync (ADR 0005).
public enum SleepMerge {
  /// One group of overlapping sleeps: the sleep to keep, with its new times, and the sleeps to delete.
  public struct Merge: Hashable, Sendable {
    public let kept: Sleep
    public let deleted: [Sleep.ID]

    public init(kept: Sleep, deleted: [Sleep.ID]) {
      self.kept = kept
      self.deleted = deleted
    }
  }

  /// The merges for `sleeps`, which can be of several children.
  ///
  /// Sleeps of one child that overlap, directly or through another sleep, form one group. A running sleep counts as
  /// open-ended. Sleeps that only touch do not overlap. Each group keeps the sleep that started first, with the
  /// lowest id on a tie, so both phones keep the same sleep. The kept sleep starts at the earliest start and keeps its
  /// kind. It ends at the latest end of the ended sleeps in the group, and it runs only when every sleep in the group
  /// runs. The merges are in the order of the kept sleeps' starts; the deleted ids are in the order of their starts.
  public static func merges(of sleeps: [Sleep]) -> [Merge] {
    let ordered = sleeps.sorted(by: Sleep.startsFirst)
    var merges: [Merge] = []
    for childID in ordered.map(\.childID).uniqued() {
      var group: [Sleep] = []
      // The end of the group so far; `nil` while the group holds a running sleep.
      var groupEnd: Date?
      for sleep in ordered where sleep.childID == childID {
        if !group.isEmpty, groupEnd.map({ sleep.start < $0 }) ?? true {
          group.append(sleep)
          if let end = groupEnd, let sleepEnd = sleep.end {
            groupEnd = max(end, sleepEnd)
          } else {
            groupEnd = nil
          }
        } else {
          if let merge = merge(group) { merges.append(merge) }
          group = [sleep]
          groupEnd = sleep.end
        }
      }
      if let merge = merge(group) { merges.append(merge) }
    }
    return merges.sorted { $0.kept.start < $1.kept.start }
  }

  private static func merge(_ group: [Sleep]) -> Merge? {
    guard group.count > 1, var kept = group.first else { return nil }
    kept.end = group.compactMap(\.end).max()
    return Merge(kept: kept, deleted: group.dropFirst().map(\.id))
  }
}
