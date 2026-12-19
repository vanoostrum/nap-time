"""Core test files share their helpers through one file (CRAFT-315). Run: python3 -m unittest discover -s scripts -p 'test_*.py'"""

import pathlib
import tempfile
import unittest

import swift_names

ROOT = pathlib.Path(__file__).resolve().parent.parent
CORE_TESTS = ROOT / "Packages" / "Core" / "Tests" / "CoreTests"
CLOSING = {"(": ")", "[": "]", "{": "}"}


def declaration_end(toks, k):
    """The index of the last token of the declaration whose `private` is toks[k].

    A function runs until its body closes. Any other declaration runs until a line break outside brackets,
    or until its body or closure closes.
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
        if not is_function and line_ends and (is_last or toks[j + 1].text != "{"):
            return j
        j += 1
    return len(toks) - 1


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
