"""Tests for export_coverage.py, with a fake `xcrun` on PATH. Run: python3 -m unittest discover -s scripts -p 'test_*.py'

Linux has no xccov, so the fake `xcrun` prints the fixture JSON of the bundle that it is given.
"""

import contextlib
import io
import json
import os
import pathlib
import tempfile
import textwrap
import unittest
from unittest import mock

from export_coverage import main
from test_metric_report import Repo

FAKE_XCRUN = textwrap.dedent(
    """\
    #!/usr/bin/env python3
    import os, pathlib, sys
    assert sys.argv[1:4] == ["xccov", "view", "--archive"] and "--json" in sys.argv, sys.argv
    print((pathlib.Path(os.environ["FAKE_XCCOV"]) / (pathlib.Path(sys.argv[-1]).name + ".json")).read_text())
    """
)


def lines(executed):
    """xccov archive lines for a file: {line: execution count}, or None for a line that is not executable."""
    found = []
    for line, count in executed.items():
        entry = {"line": line, "isExecutable": count is not None}
        if count is not None:
            entry["executionCount"] = count
        found.append(entry)
    return found


class ExportTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = pathlib.Path(tmp.name)
        (self.tmp / "repo").mkdir()
        self.repo = Repo(self.tmp / "repo")
        self.repo.write(".gitignore", "build/\n")
        self.repo.write("App/A.swift", "a\nb\nc\nd\ne\n")
        self.repo.write("App/OnlyStore.swift", "a\nb\n")
        self.repo.write("App/NotReported.swift", "a\n")
        self.repo.commit()
        self.repo.write("App/Untracked.swift", "u\n")
        self.repo.write("build/DerivedData/Gen.swift", "g\n")
        root = self.repo.root.resolve()
        # The UI tests ran line 2 of A.swift, the store tests line 3. Line 4 ran in neither.
        ui = {
            f"{root}/App/A.swift": lines({1: None, 2: 4, 3: 0, 4: 0, 5: None}),
            f"{root}/App/Untracked.swift": lines({1: 1}),
            f"{root}/build/DerivedData/Gen.swift": lines({1: 1}),
            "/Applications/Xcode.app/SDK/Elsewhere.swift": lines({1: 1}),
        }
        store = {
            f"{root}/App/A.swift": lines({1: None, 2: 0, 3: 2, 4: 0, 5: None}),
            f"{root}/App/OnlyStore.swift": lines({1: 0, 2: 1}),
        }
        self.fixtures = self.tmp / "fixtures"
        self.fixtures.mkdir()
        (self.fixtures / "UI.xcresult.json").write_text(json.dumps(ui))
        (self.fixtures / "Store.xcresult.json").write_text(json.dumps(store))
        bin_dir = self.tmp / "bin"
        bin_dir.mkdir()
        (bin_dir / "xcrun").write_text(FAKE_XCRUN)
        (bin_dir / "xcrun").chmod(0o755)
        env = {"PATH": f"{bin_dir}{os.pathsep}{os.environ['PATH']}", "FAKE_XCCOV": str(self.fixtures)}
        self.output = self.tmp / "out" / "coverage.json"
        cwd = os.getcwd()
        os.chdir(self.repo.root)
        try:
            with mock.patch.dict(os.environ, env), contextlib.redirect_stdout(io.StringIO()):
                self.code = main([str(self.output), "build/UI.xcresult", "build/Store.xcresult"])
        finally:
            os.chdir(cwd)
        self.files = {entry["path"]: entry for entry in json.loads(self.output.read_text())["files"]}

    def test_the_export_exits_0(self):
        self.assertEqual(self.code, 0)

    def test_a_line_is_covered_when_either_bundle_ran_it(self):
        entry = self.files["App/A.swift"]
        self.assertEqual(entry["executable"], [2, 3, 4])
        self.assertEqual(entry["covered"], [2, 3])

    def test_each_entry_has_the_git_blob_id_of_the_file(self):
        self.assertEqual(self.files["App/A.swift"]["blob"], self.repo.git("rev-parse", "HEAD:App/A.swift").strip())

    def test_a_file_that_only_one_bundle_reports_is_kept(self):
        self.assertEqual(self.files["App/OnlyStore.swift"]["covered"], [2])

    def test_only_tracked_files_inside_the_checkout_have_entries_with_repo_relative_paths(self):
        self.assertEqual(sorted(self.files), ["App/A.swift", "App/OnlyStore.swift"])


if __name__ == "__main__":
    unittest.main()
