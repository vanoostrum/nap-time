import Core
import NapTimeStore
import SwiftUI

/// The child form over Home or Settings: "Add a child", or "Edit child" with "Delete <name>". It adds, updates, and
/// deletes the child in the store, and tells its caller how the form ended. The caller closes it on every outcome.
/// A delete runs before the form closes, so a failed delete keeps "Edit child" open under its alert.
struct ChildCover: View {
  enum Kind {
    case add
    case edit(Child.ID)
  }

  enum Outcome {
    case cancelled
    case added(Child.ID)
    case saved
    /// The child was deleted. `wasLast` is true when the family has no child left.
    case deleted(wasLast: Bool)
  }

  let store: FamilyStore
  let kind: Kind
  let today: CalendarDate
  let calendar: Calendar
  let onDone: (Outcome) -> Void

  var body: some View {
    switch kind {
    case .add:
      ChildFormView(
        kind: .another, today: today, calendar: calendar,
        onSave: { name, birthDate, photo in
          let child = try await store.add(name: name, birthDate: birthDate, photo: photo)
          onDone(.added(child.id))
        },
        onCancel: { onDone(.cancelled) })
    case .edit(let id):
      if let index = store.children.firstIndex(where: { $0.id == id }) {
        ChildFormView(
          kind: .edit(store.children[index], index: index), today: today, calendar: calendar,
          onlyOnThisPhone: store.onlyOnThisPhone.contains(id),
          onSave: { name, birthDate, photo in
            try await store.update(id, name: name, birthDate: birthDate, newPhoto: photo)
            onDone(.saved)
          },
          onCancel: { onDone(.cancelled) },
          onDelete: {
            let wasLast = store.children.count == 1
            try store.delete(id)
            onDone(.deleted(wasLast: wasLast))
          })
      }
    }
  }
}
