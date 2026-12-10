import Core
import CoreData
import Foundation

/// The mapping between the managed objects of the Core Data model and the Core values `Child` and `Sleep`.
extension FamilyStore {
  enum Key {
    static let entity = "Child"
    static let identifier = "identifier"
    static let name = "name"
    static let birthYear = "birthYear"
    static let birthMonth = "birthMonth"
    static let birthDay = "birthDay"
    static let photo = "photo"
    static let addedAt = "addedAt"
  }

  enum SleepKey {
    static let entity = "Sleep"
    static let start = "start"
    static let end = "end"
    static let kind = "kind"
    static let child = "child"
  }

  /// The child that a `Child` object holds, or `nil` when a field is missing.
  nonisolated static func child(from object: NSManagedObject) -> Child? {
    guard let id = object.value(forKey: Key.identifier) as? UUID,
      let year = object.value(forKey: Key.birthYear) as? Int,
      let month = object.value(forKey: Key.birthMonth) as? Int,
      let day = object.value(forKey: Key.birthDay) as? Int,
      let birthDate = CalendarDate(year: year, month: month, day: day)
    else { return nil }
    return Child(
      id: id, name: object.value(forKey: Key.name) as? String ?? "", birthDate: birthDate,
      photo: object.value(forKey: Key.photo) as? Data)
  }

  /// The sleep that a `Sleep` object holds, or `nil` when a field is missing.
  nonisolated static func sleep(from object: NSManagedObject) -> Sleep? {
    guard let id = object.value(forKey: Key.identifier) as? UUID,
      let childID = (object.value(forKey: SleepKey.child) as? NSManagedObject)?.value(forKey: Key.identifier)
        as? UUID,
      let start = object.value(forKey: SleepKey.start) as? Date
    else { return nil }
    let kind = (object.value(forKey: SleepKey.kind) as? String).flatMap(SleepKind.init(rawValue:)) ?? .nap
    return Sleep(
      id: id, childID: childID, start: start, end: object.value(forKey: SleepKey.end) as? Date, kind: kind)
  }

  /// Writes the fields of a sleep, but not its id and its child. The one place that writes them.
  nonisolated static func write(start: Date, end: Date?, kind: SleepKind, to object: NSManagedObject) {
    object.setValue(start, forKey: SleepKey.start)
    object.setValue(end, forKey: SleepKey.end)
    object.setValue(kind.rawValue, forKey: SleepKey.kind)
  }

  func write(name: String, birthDate: CalendarDate, to object: NSManagedObject) {
    object.setValue(name, forKey: Key.name)
    object.setValue(Int32(birthDate.year), forKey: Key.birthYear)
    object.setValue(Int16(birthDate.month), forKey: Key.birthMonth)
    object.setValue(Int16(birthDate.day), forKey: Key.birthDay)
  }
}
