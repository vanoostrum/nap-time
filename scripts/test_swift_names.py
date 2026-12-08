"""Tests for the Swift declaration scanner of metric_report.py: the names and spans of functions.

The names have many input combinations, and each end-to-end case of the report costs two Swift builds,
so the scanner has its own tests. Run: python3 -m unittest discover -s scripts -p 'test_*.py'
"""

import textwrap
import unittest

from metric_report import functions_of


def scan(source):
    """(name, keyword line, end line) of each function in source."""
    return [(f.name, f.line, f.end) for f in functions_of(textwrap.dedent(source).lstrip("\n"))]


class NameTests(unittest.TestCase):
    def test_a_method_names_its_type_and_its_argument_labels(self):
        found = scan(
            """
            struct Cart {
              func add(_ item: Item, quantity: Int) {
              }
            }
            """
        )
        self.assertEqual(found, [("Cart.add(_:quantity:)", 2, 3)])

    def test_a_function_without_parameters_has_empty_parentheses(self):
        self.assertEqual(scan("func reset() {}\n"), [("reset()", 1, 1)])

    def test_a_parameter_without_a_label_uses_its_name_as_the_label(self):
        self.assertEqual(scan("func end(at date: Date, reason: String) {}\n")[0][0], "end(at:reason:)")

    def test_an_initializer_is_named_init(self):
        found = scan(
            """
            enum Mode {
              init?(from text: String) {
              }
              init() {}
            }
            """
        )
        self.assertEqual([name for name, _, _ in found], ["Mode.init(from:)", "Mode.init()"])

    def test_nested_types_are_joined_with_a_dot(self):
        found = scan(
            """
            extension Chart where Value: Numeric {
              final class Axis<T>: Base {
                func tick(_ value: T) -> String { "" }
              }
            }
            """
        )
        self.assertEqual(found, [("Chart.Axis.tick(_:)", 3, 3)])

    def test_a_nested_function_names_its_outer_function(self):
        found = scan(
            """
            struct Chart {
              func path(in rect: CGRect) -> Path {
                func point(_ x: Double, _ y: Double) -> CGPoint {
                  CGPoint(x: x, y: y)
                }
                return Path()
              }
            }
            """
        )
        self.assertEqual(found, [("Chart.path(in:)", 2, 7), ("Chart.path(in:).point(_:_:)", 3, 5)])

    def test_an_operator_function_keeps_its_operator(self):
        found = scan("struct Day {\n  static func < (lhs: Day, rhs: Day) -> Bool { true }\n}\n")
        self.assertEqual(found[0][0], "Day.<(_:_:)")

    def test_a_generic_function_drops_its_generic_parameters(self):
        self.assertEqual(scan("func first<T: Equatable>(of items: [T]) -> T? { nil }\n")[0][0], "first(of:)")

    def test_an_actor_and_a_protocol_extension_name_their_methods(self):
        found = scan(
            """
            actor Store {
              func save() async throws {}
            }
            extension Store.Kind {
              func describe() {}
            }
            """
        )
        self.assertEqual([name for name, _, _ in found], ["Store.save()", "Store.Kind.describe()"])

    def test_class_func_is_a_method_of_the_type_not_a_class(self):
        found = scan("class Clock {\n  class func now() -> Date { Date() }\n  class var zero: Int { 0 }\n}\n")
        self.assertEqual(found, [("Clock.now()", 2, 2)])


class SpanTests(unittest.TestCase):
    def test_braces_in_strings_and_comments_do_not_count(self):
        found = scan(
            """
            struct Text {
              func show() {
                let a = "{ not a brace"
                let b = #"raw " { "#
                let c = \"""
                  } multi-line {
                  \"""
                // a comment with a } brace
                /* a block comment { /* nested } */ } */
                print("\\(a.count > 1 ? "}" : "{") done", b, c)
              }
              func next() {}
            }
            """
        )
        self.assertEqual(found, [("Text.show()", 2, 11), ("Text.next()", 12, 12)])

    def test_a_multi_line_signature_with_attributes_and_defaults_keeps_its_name(self):
        found = scan(
            """
            struct Timer {
              @MainActor
              @discardableResult
              public static func start(
                at date: Date = .now,
                label: String = "{",
                done: @escaping () -> Void = { print("}") }
              ) async throws -> Bool where Self: Sendable {
                true
              }
            }
            """
        )
        self.assertEqual(found, [("Timer.start(at:label:done:)", 4, 10)])

    def test_computed_properties_and_subscripts_are_not_functions(self):
        found = scan(
            """
            struct HomeView: View {
              var body: some View {
                Text("Hi")
              }
              var count: Int {
                get { 1 }
                set { print(newValue) }
              }
              subscript(index: Int) -> Int { index }
              let closure = { (x: Int) in x }
              func tap() {}
            }
            """
        )
        self.assertEqual(found, [("HomeView.tap()", 11, 11)])

    def test_a_declaration_without_a_body_has_no_span(self):
        found = scan(
            """
            protocol Clock {
              func now() -> Date
              init(seed: Int)
              var zone: TimeZone { get }
            }
            func after() {}
            """
        )
        self.assertEqual(found, [("after()", 6, 6)])

    def test_a_closure_in_a_function_belongs_to_the_function(self):
        found = scan(
            """
            func load() {
              items.forEach { item in
                if item.isEmpty { return }
              }
            }
            """
        )
        self.assertEqual(found, [("load()", 1, 5)])

    def test_both_branches_of_an_if_debug_are_scanned(self):
        found = scan(
            """
            enum Schema {
              #if DEBUG
              static func fill() {}
              #else
              static func fill() {}
              #endif
            }
            """
        )
        self.assertEqual(found, [("Schema.fill()", 3, 3), ("Schema.fill()", 5, 5)])

    def test_a_function_starts_at_its_first_attribute_for_the_tool_line(self):
        source = "struct A {\n  @MainActor\n  func run() {}\n}\n"
        function = functions_of(source)[0]
        self.assertEqual((function.start, function.line, function.end), (2, 3, 3))


if __name__ == "__main__":
    unittest.main()
