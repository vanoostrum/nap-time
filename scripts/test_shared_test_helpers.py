"""Core test files share their helpers through one file (CRAFT-315). Run: python3 -m unittest discover -s scripts -p 'test_*.py'"""

import pathlib
import tempfile
import unittest

import swift_names

ROOT = pathlib.Path(__file__).resolve().parent.parent
CORE_TESTS = ROOT / "Packages" / "Core" / "Tests" / "CoreTests"
CLOSING = {"(": ")", "[": "]", "{": "}"}
POSTFIX = {"!", "?"}
# The characters of an operator token that closes a generic type, such as `>` or `>?`, or that is a postfix `!` or `?`.
ENDS_A_TYPE = {">", "!", "?"}


def declaration_end(toks, k):
    """The index of the last token of the declaration whose `private` is toks[k].

    A function runs until its body closes. Any other declaration runs until a line break outside brackets
    where it does not go on, as `goes_on` says, or until its body or closure closes.
    """
    is_function = any(tok.text == "func" for tok in toks[k + 1 : k + 3])
    j = k + 1
    while j < len(toks):
        text = toks[j].text
        if text in CLOSING:
            close = swift_names.matching(toks, j, text, CLOSING[text])
            if text == "{":
                return close
            j = close
        is_last = j + 1 == len(toks)
        line_ends = is_last or toks[j + 1].line > toks[j].line
        if not is_function and line_ends and (is_last or not goes_on(toks[j], toks[j + 1])):
            return j
        j += 1
    return len(toks) - 1


def goes_on(last, next_):
    """Whether the declaration goes on past the line that ends with `last`, onto the line of `next_`.

    It goes on into a body or closure, after a binary operator such as `=` at the end of the line, and into a
    line that starts with an operator such as `.`. A line that ends a type or a value goes on into nothing:
    the `>` of a generic type, alone or with a postfix `!` or `?`, and a postfix `...`.
    """
    ends_a_value = set(last.text) <= ENDS_A_TYPE or last.text == "..."
    return (
        next_.text == "{"
        or (is_operator(last) and not ends_a_value)
        or (is_operator(next_) and next_.text not in POSTFIX)
    )


def is_operator(tok):
    """Whether a token of `swift_names` is an operator or an arrow, as its token pattern reads it."""
    match = swift_names.TOKEN.fullmatch(tok.text)
    return match is not None and match.lastgroup in ("op", "arrow")


def private_declarations(text):
    """The text of each private declaration in a Swift file, whitespace folded, without its `private`.

    It finds each declaration with the tokens of `swift_names`, so a bracket in a string or a comment counts for
    nothing.
    """
    lines, toks, found = text.splitlines(), swift_names.tokens(text), []
    for k, tok in enumerate(toks):
        if tok.text != "private":
            continue
        end = toks[declaration_end(toks, k)].line
        first = lines[tok.line - 1].split("private", 1)[1]
        found.append(" ".join(" ".join([first, *lines[tok.line : end]]).split()))
    return found


def copies(files):
    """{declaration: files} of each private declaration that two or more files hold."""
    holders = {}
    for path in files:
        for declaration in set(private_declarations(path.read_text(encoding="utf-8"))):
            holders.setdefault(declaration, []).append(path.name)
    return {declaration: names for declaration, names in holders.items() if len(names) > 1}


class SharedTestHelperTests(unittest.TestCase):
    def test_no_two_core_test_files_hold_a_private_copy_of_one_helper(self):
        self.assertEqual(copies(sorted(CORE_TESTS.glob("*.swift"))), {})

    def test_a_copied_constant_is_found(self):
        self.assertEqual(
            copies_of({"A.swift": '  private let utc = TimeZone(identifier: "UTC")!\n', "B.swift": '  private let utc = TimeZone(identifier: "UTC")!\n'}),
            {'let utc = TimeZone(identifier: "UTC")!': ["A.swift", "B.swift"]},
        )

    def test_a_copied_function_is_found_with_its_body(self):
        helper = "  private func night(_ start: String) -> Sleep {\n    make(start)\n  }\n"
        self.assertEqual(
            copies_of({"A.swift": helper, "B.swift": helper}),
            {"func night(_ start: String) -> Sleep { make(start) }": ["A.swift", "B.swift"]},
        )

    def test_helpers_with_one_name_and_different_bodies_are_not_copies(self):
        self.assertEqual(
            copies_of({
                "A.swift": "  private func night(_ start: String) -> Sleep {\n    make(start)\n  }\n",
                "B.swift": "  private func night(_ start: String) -> Sleep {\n    make(start, kind: .night)\n  }\n",
            }),
            {},
        )

    def test_a_signature_over_several_lines_keeps_its_body(self):
        helper = "  private func sleep(\n    _ start: String\n  ) -> Sleep {\n    make(start)\n  }\n"
        self.assertEqual(
            private_declarations(helper), ["func sleep( _ start: String ) -> Sleep { make(start) }"]
        )

    def test_a_bracket_in_a_string_or_a_comment_ends_no_declaration(self):
        helper = '  private func open() -> String { "(" }  // ) {\n  private let next = 1\n'
        self.assertEqual(private_declarations(helper), ['func open() -> String { "(" } // ) {', "let next = 1"])

    def test_a_private_in_a_comment_is_no_declaration(self):
        self.assertEqual(private_declarations("  // private let gone = 1\n"), [])

    def test_a_copy_with_a_bracket_in_a_string_is_found(self):
        helper = '  private func open() -> String { "(" }\n'
        self.assertEqual(
            copies_of({"A.swift": helper + "  let a = 1\n", "B.swift": helper + "  let b = 2\n"}),
            {'func open() -> String { "(" }': ["A.swift", "B.swift"]},
        )

    def test_a_value_that_wraps_onto_the_next_line_is_read_whole(self):
        helper = "  private let mila =\n    Child(name: \"Mila\")\n  private let next = 1\n"
        self.assertEqual(private_declarations(helper), ['let mila = Child(name: "Mila")', "let next = 1"])

    def test_wrapped_declarations_with_one_first_line_and_different_values_are_not_copies(self):
        self.assertEqual(
            copies_of({
                "A.swift": "  private let mila =\n    Child(name: \"Mila\")\n",
                "B.swift": "  private let mila =\n    Child(name: \"Noah\")\n",
            }),
            {},
        )

    def test_a_copied_wrapped_declaration_is_found_once_with_its_value(self):
        helper = "  private let mila =\n    Child(name: \"Mila\")\n"
        self.assertEqual(
            copies_of({"A.swift": helper, "B.swift": helper}),
            {'let mila = Child(name: "Mila")': ["A.swift", "B.swift"]},
        )

    def test_a_value_that_goes_on_with_an_operator_on_the_next_line_is_read_whole(self):
        helper = "  private let start = today\n    .addingTimeInterval(60)\n  private let next = 1\n"
        self.assertEqual(private_declarations(helper), ["let start = today .addingTimeInterval(60)", "let next = 1"])

    def test_a_one_line_declaration_ends_at_its_own_line(self):
        helper = '  private let utc = TimeZone(identifier: "UTC")!\n  private let next = 1\n'
        self.assertEqual(private_declarations(helper), ['let utc = TimeZone(identifier: "UTC")!', "let next = 1"])

    def test_a_line_that_ends_a_type_or_a_value_ends_its_declaration(self):
        for line in [
            "private var ids: Set<String>",
            "private var ids: Set<String>?",
            "private var ids: Set<String>!",
            "private typealias Pair = Dictionary<String, Int>",
            "private let range = 0...",
        ]:
            with self.subTest(line=line):
                self.assertEqual(
                    private_declarations(f"  {line}\n  private let next = 1\n"),
                    [line.removeprefix("private "), "let next = 1"],
                )

    def test_a_copy_that_ends_with_a_generic_type_is_found(self):
        self.assertEqual(
            copies_of({
                "A.swift": "  private var ids: Set<String>\n  private let a = 1\n",
                "B.swift": "  private var ids: Set<String>\n  private let b = 2\n",
            }),
            {"var ids: Set<String>": ["A.swift", "B.swift"]},
        )


def copies_of(sources):
    """copies() over files with these names and texts, in a temporary folder."""
    with tempfile.TemporaryDirectory() as folder:
        paths = []
        for name, text in sources.items():
            path = pathlib.Path(folder) / name
            path.write_text(text, encoding="utf-8")
            paths.append(path)
        return copies(paths)


if __name__ == "__main__":
    unittest.main()
