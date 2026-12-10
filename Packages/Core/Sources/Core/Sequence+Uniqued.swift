extension Sequence where Element: Hashable {
  /// The elements in order, with only the first of each equal element.
  func uniqued() -> [Element] {
    var seen = Set<Element>()
    return filter { seen.insert($0).inserted }
  }
}
