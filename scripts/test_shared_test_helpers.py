"""Core test files share their helpers through one file (CRAFT-315). Run: python3 -m unittest discover -s scripts -p 'test_*.py'"""

import pathlib
import re
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
CORE_TESTS = ROOT / "Packages" / "Core" / "Tests" / "CoreTests"
PRIVATE = re.compile(r"^\s*private\s+(?P<rest>(static\s+)?(let|var|func)\b.*)$")


def depth(line):
    """How many brackets a line opens, less the ones it closes."""
    return sum(line.count(c) for c in "([{") - sum(line.count(c) for c in ")]}")


def private_declarations(text):
    """The text of each private declaration in a Swift file, whitespace folded, without its `private`.

    A declaration runs until its brackets close. A function or a computed property also runs until its body opens.
    """
    found, lines = [], text.splitlines()
    for start, line in enumerate(lines):
        match = PRIVATE.match(line)
        if not match:
            continue
        parts = [match.group("rest")]
        has_body = parts[0].startswith(("func", "static func")) or "=" not in parts[0]
        open_brackets, number = depth(parts[0]), start
        while (open_brackets > 0 or (has_body and "{" not in "".join(parts))) and number + 1 < len(lines):
            number += 1
            parts.append(lines[number])
            open_brackets += depth(lines[number])
        found.append(" ".join(" ".join(parts).split()))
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
