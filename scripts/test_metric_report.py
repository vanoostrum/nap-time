"""Tests for metric_report.py, on small temporary git repos. Run: python3 -m unittest discover -s scripts -p 'test_*.py'

The cases marked `needs_swift` build and test Swift packages with the real Swift and SwiftLint, which
scripts/verify.sh and the Core (Linux) job install first. Outside CI, they skip when the tools are missing.
"""

import contextlib
import io
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import textwrap
import unittest

import git_files
import metric_report
from metric_report import main

SCRIPT = pathlib.Path(metric_report.__file__).resolve()
STACKS = "| Stacks | `App/` → `swift-ios`, `Packages/` → `swift-ios` |\n"
# A file of 7 lines with one clone of more than 50 tokens when it is in two files.
CLONE = textwrap.dedent(
    """\
    let table = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20]
    let names = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n"]
    let pairs = [(1, "a"), (2, "b"), (3, "c"), (4, "d"), (5, "e"), (6, "f"), (7, "g")]
    let total = table.reduce(0, +) + names.count + pairs.count * 2 - table.count / 3
    let label = names.joined(separator: ", ") + String(total) + String(pairs.count)
    let check = total > 10 && names.isEmpty == false && pairs.first?.0 == 1 && table.last == 20
    let empty = check ? label : ""
    """
)
# The complexity values below are McCabe counts, SwiftLint 0.65.1's count plus 1, as the swift-ios profile
# says: two `if` statements give 3, and three give 4. A function with no branch point has complexity 1.
PACKAGE = textwrap.dedent(
    """\
    // swift-tools-version:6.0
    import PackageDescription

    let package = Package(
      name: "Lib",
      targets: [.target(name: "Lib"), .testTarget(name: "LibTests", dependencies: ["Lib"])]
    )
    """
)
LIB = textwrap.dedent(
    """\
    public enum Lib {
      public static func sign(_ value: Int) -> Int {
        if value < 0 { return -1 }
        if value == 0 { return 0 }
        return 1
      }

      public static func unused(_ value: Int) -> Int {
        if value > 9 { return 9 }
        if value > 8 { return 8 }
        return value
      }
    }
    """
)
LIB_TESTS = textwrap.dedent(
    """\
    import Lib
    import Testing

    @Suite struct LibTests {
      @Test("A negative value has the sign -1") func negative() { #expect(Lib.sign(-3) == -1) }
      @Test("A positive value has the sign 1") func positive() { #expect(Lib.sign(3) == 1) }
      @Test("Zero has the sign 0") func zero() { #expect(Lib.sign(0) == 0) }
    }
    """
)


def tools_found():
    path = metric_report.tool_env()["PATH"]
    return metric_report.swiftlint_path().is_file() and shutil.which("swift", path=path) is not None


# In CI the tools must be there, so a missing tool fails the case instead of skipping it.
needs_swift = unittest.skipUnless(os.environ.get("CI") or tools_found(), "needs Swift and SwiftLint")


def git(cwd, *args):
    """Run git in cwd with a test identity, and return its output."""
    return git_files.git(cwd, "-c", "user.name=t", "-c", "user.email=t@example.com", *args)


class Repo:
    """A temporary git repo with a `main` branch as the PR base and a `feature` branch as the head."""

    def __init__(self, root):
        self.root = pathlib.Path(root)
        self.git("init", "-q", "-b", "main")
        self.write(".claude/craft.md", STACKS)

    def git(self, *args):
        return git(self.root, *args)

    def write(self, path, text):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)

    def commit(self, message="change"):
        self.git("add", "-A", "-f", ".")
        self.git("commit", "-q", "-m", message)

    def branch(self):
        self.git("checkout", "-q", "-b", "feature")

    def head(self):
        return self.git("rev-parse", "HEAD").strip()

    def report(self, *argv):
        """Return (exit code, output lines) of main(argv), run in the repo."""
        out = io.StringIO()
        cwd = os.getcwd()
        os.chdir(self.root)
        try:
            with contextlib.redirect_stdout(out):
                code = main(list(argv) or ["--base", "main"])
        finally:
            os.chdir(cwd)
        return code, out.getvalue().splitlines()

    def run_script(self, env, *argv):
        """Return (exit code, output lines) of the script in a new process with env."""
        result = subprocess.run(
            [sys.executable, str(SCRIPT), *argv], cwd=self.root, env=env, capture_output=True, text=True
        )
        return result.returncode, result.stdout.splitlines()


def rows(lines):
    """The table rows of a report, as lists of cells, without the header."""
    table = [line for line in lines if line.startswith("| ") and not line.startswith("| Metric |")]
    return [[cell.strip() for cell in line.strip("|").split("|")] for line in table]


def row(lines, metric, where):
    found = [cells for cells in rows(lines) if cells[0] == metric and cells[1] == where]
    return found[0] if found else None


def not_measured(lines):
    return [line for line in lines if line.startswith("Not measured:")]


class ReportCase(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.repo = Repo(tmp.name)


class FormTests(ReportCase):
    def test_a_missing_merge_base_gives_a_not_measured_line_per_metric(self):
        self.repo.write("App/A.swift", "let a = 1\n")
        self.repo.commit()
        code, lines = self.repo.report("--base", "origin/nowhere")
        self.assertEqual(code, 0)
        self.assertEqual(
            not_measured(lines),
            [f"Not measured: {metric} — no merge base with origin/nowhere" for metric in metric_report.METRICS],
        )
        self.assertEqual(rows(lines), [])

    def test_a_pr_without_a_swift_change_has_no_rows(self):
        self.repo.write("App/A.swift", "let a = 1\n")
        self.repo.commit()
        self.repo.branch()
        self.repo.write("README.md", "Nap Time\n")
        self.repo.commit()
        code, lines = self.repo.report()
        self.assertEqual(code, 0)
        self.assertEqual(lines[0], f"Head: {self.repo.head()}")
        self.assertTrue(lines[1].startswith("Tools: "))
        self.assertIn("| Metric | Where | Base | Head |", lines)
        self.assertEqual(rows(lines), [])

    def test_the_pr_form_holds_no_thresholds(self):
        self.repo.write("App/A.swift", "let a = 1\n")
        self.repo.commit()
        self.repo.branch()
        self.repo.write("App/A.swift", "let a = 1\nlet b = 2\n")
        self.repo.commit()
        _, lines = self.repo.report()
        # The Head: line holds a random commit hash, which can contain 800.
        text = "\n".join(line for line in lines if not line.startswith("Head: "))
        self.assertNotIn("Threshold", text)
        self.assertNotIn("800", text)

    def test_a_dirty_tree_is_measured_and_marked(self):
        self.repo.write("App/A.swift", "let a = 1\n")
        self.repo.commit()
        self.repo.branch()
        self.repo.write("App/A.swift", "let a = 1\nlet b = 2\nlet c = 3\n")
        _, lines = self.repo.report()
        self.assertEqual(lines[0], f"Head: {self.repo.head()}-dirty")
        self.assertEqual(row(lines, "file length", "App/A.swift"), ["file length", "App/A.swift", "1", "3"])

    def test_an_untracked_file_is_not_measured(self):
        self.repo.write("App/A.swift", "let a = 1\n")
        self.repo.commit()
        self.repo.branch()
        self.repo.write("App/New.swift", "let n = 1\n")
        _, lines = self.repo.report("--codebase")
        self.assertIsNone(row(lines, "file length", "App/New.swift"))
        self.assertEqual(lines[0], f"Head: {self.repo.head()}")


class FileMetricTests(ReportCase):
    def setUp(self):
        super().setUp()
        self.repo.write("App/Old.swift", "let a = 1\nlet b = 2\n")
        self.repo.write("App/Gone.swift", "let g = 1\n")
        self.repo.write("App/Kept.swift", "let k = 1\n")
        self.repo.commit()
        self.repo.branch()
        self.repo.git("mv", "App/Old.swift", "App/Renamed.swift")
        self.repo.git("rm", "-q", "App/Gone.swift")
        self.repo.write("App/Kept.swift", "let k = 1\nlet l = 2\nlet m = 3\n")
        self.repo.write("App/New.swift", CLONE)
        self.repo.write("App/Copy.swift", CLONE)
        self.repo.write("Packages/Lib/Tests/LibTests/Copy.swift", CLONE)
        self.repo.write("Packages/Lib/.build/Generated.swift", "let x = 1\n")
        self.repo.write("App/NapTime.xcodeproj/Generated.swift", "let x = 1\n")
        self.repo.write("scripts/Tool.swift", "let x = 1\n")
        self.repo.commit()
        _, self.lines = self.repo.report()

    def test_a_new_file_has_no_base(self):
        self.assertEqual(row(self.lines, "file length", "App/New.swift"), ["file length", "App/New.swift", "—", "7"])

    def test_a_changed_file_has_its_base_and_its_head(self):
        self.assertEqual(row(self.lines, "file length", "App/Kept.swift"), ["file length", "App/Kept.swift", "1", "3"])

    def test_a_renamed_file_takes_its_base_from_the_old_path(self):
        self.assertEqual(
            row(self.lines, "file length", "App/Renamed.swift"), ["file length", "App/Renamed.swift", "2", "2"]
        )

    def test_a_deleted_file_has_no_row(self):
        self.assertEqual([cells for cells in rows(self.lines) if "Gone" in cells[1]], [])

    def test_skipped_folders_and_paths_outside_stacks_have_no_rows(self):
        wheres = {cells[1] for cells in rows(self.lines)}
        for path in [".build/", ".xcodeproj/", "scripts/"]:
            with self.subTest(path=path):
                self.assertEqual([where for where in wheres if path in where], [])

    @unittest.skipUnless(shutil.which("npx"), "needs npx")
    def test_duplication_counts_the_lines_in_a_clone_and_skips_test_targets(self):
        self.assertEqual(row(self.lines, "duplication", "App/New.swift"), ["duplication", "App/New.swift", "—", "7"])
        self.assertEqual(row(self.lines, "duplication", "App/Kept.swift"), ["duplication", "App/Kept.swift", "0", "0"])
        self.assertIsNone(row(self.lines, "duplication", "Packages/Lib/Tests/LibTests/Copy.swift"))
        self.assertIsNotNone(row(self.lines, "file length", "Packages/Lib/Tests/LibTests/Copy.swift"))


class MissingToolTests(ReportCase):
    def test_missing_tools_give_not_measured_lines_and_exit_0(self):
        self.repo.write("App/A.swift", "func a() {}\n")
        self.repo.commit()
        with tempfile.TemporaryDirectory() as home:
            env = {"PATH": "/usr/bin:/bin", "HOME": home}
            code, lines = self.repo.run_script(env, "--codebase")
        self.assertEqual(code, 0)
        found = "\n".join(not_measured(lines))
        for metric in ("complexity", "crap"):
            self.assertIn(f"Not measured: {metric} — SwiftLint", found)
        if not shutil.which("npx", path="/usr/bin:/bin"):
            self.assertIn("Not measured: duplication — npx not found", found)
        self.assertEqual(row(lines, "file length", "App/A.swift"), ["file length", "App/A.swift", "1"])
        self.assertIsNone(row(lines, "complexity", "App/A.swift:a()"))


def package_repo(root):
    """A repo with the package Lib and one app file, on main, and the feature branch checked out."""
    pathlib.Path(root).mkdir(parents=True, exist_ok=True)
    repo = Repo(root)
    repo.write("Packages/Lib/Package.swift", PACKAGE)
    repo.write("Packages/Lib/Sources/Lib/Lib.swift", LIB)
    repo.write("Packages/Lib/Tests/LibTests/LibTests.swift", LIB_TESTS)
    repo.write("App/Model.swift", "struct Model {\n  func name() -> String { \"\" }\n}\n")
    repo.write(".gitignore", ".build/\n")
    repo.commit()
    repo.branch()
    return repo


@needs_swift
class PullRequestTests(unittest.TestCase):
    """One PR on a package: lines added above a changed function, a new function, and a collision."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        repo = package_repo(cls.tmp.name)
        lib = LIB.replace(
            "public enum Lib {\n",
            "public enum Lib {\n  // Two new lines move sign(_:) down.\n  public static let zero = 0\n\n",
        ).replace("if value > 9 { return 9 }", "if value > 9 { return 9 }\n    if value < -9 { return -9 }")
        lib += "\npublic func clamp(_ value: Int) -> Int {\n  if value > 1 { return 1 }\n  if value < 0 { return 0 }\n  return value\n}\n"
        repo.write("Packages/Lib/Sources/Lib/Lib.swift", lib)
        repo.write(
            "App/Model.swift",
            "struct Model {\n  func name() -> String { \"\" }\n  #if DEBUG\n  static func fill() {}\n"
            "  #else\n  static func fill() {}\n  #endif\n}\n",
        )
        repo.commit()
        cls.head = repo.head()
        cls.code, cls.lines = repo.report()

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_the_report_exits_0_with_the_tools_line(self):
        self.assertEqual(self.code, 0)
        self.assertRegex(
            self.lines[1], r"^Tools: complexity: SwiftLint \S+, crap: swift test coverage \(Swift \S+\), "
            r"Screenshots coverage\.json, and SwiftLint \S+, "
        )  # fmt: skip

    def test_a_changed_function_keeps_its_base_value_after_it_moved_down(self):
        where = "Packages/Lib/Sources/Lib/Lib.swift:Lib.unused(_:)"
        self.assertEqual(row(self.lines, "complexity", where), ["complexity", where, "3", "4"])

    def test_an_untouched_function_that_only_moved_has_no_row(self):
        self.assertIsNone(row(self.lines, "complexity", "Packages/Lib/Sources/Lib/Lib.swift:Lib.sign(_:)"))

    def test_a_new_function_has_no_base(self):
        where = "Packages/Lib/Sources/Lib/Lib.swift:clamp(_:)"
        self.assertEqual(row(self.lines, "complexity", where), ["complexity", where, "—", "3"])

    def test_crap_of_a_function_that_no_test_runs_counts_it_uncovered(self):
        # complexity² × (1 − 0)³ + complexity, with complexity 3 at the base and 4 at the head.
        where = "Packages/Lib/Sources/Lib/Lib.swift:Lib.unused(_:)"
        self.assertEqual(row(self.lines, "crap", where), ["crap", where, "12.0", "20.0"])

    def test_crap_rows_cover_package_sources_and_ios_files_with_coverage(self):
        # The repo has no origin, so App/ has no coverage: it gets no crap row.
        self.assertEqual([cells for cells in rows(self.lines) if cells[0] == "crap" and "App/" in cells[1]], [])
        self.assertIsNotNone(row(self.lines, "crap", "Packages/Lib/Sources/Lib/Lib.swift:Lib.unused(_:)"))
        self.assertIsNotNone(row(self.lines, "complexity", "App/Model.swift:4"))

    def test_two_declarations_with_one_name_are_named_by_their_line(self):
        self.assertEqual(row(self.lines, "complexity", "App/Model.swift:4"), ["complexity", "App/Model.swift:4", "—", "1"])
        self.assertIsNotNone(row(self.lines, "complexity", "App/Model.swift:6"))
        self.assertIsNone(row(self.lines, "complexity", "App/Model.swift:Model.fill()"))

    def test_only_the_ios_coverage_is_left_unmeasured(self):
        self.assertEqual(
            [line for line in not_measured(self.lines) if "duplication" not in line],
            [f"Not measured: crap — no iOS coverage for App/ at {self.head[:7]} (fetch of screenshots/feature failed)"],
        )


@needs_swift
class FailedTestsTests(ReportCase):
    def test_failed_tests_at_the_head_leave_crap_unmeasured_and_print_the_rest(self):
        repo = package_repo(self.repo.root / "p")
        repo.write("Packages/Lib/Sources/Lib/Lib.swift", LIB.replace("return -1", "return 7"))
        repo.commit()
        code, lines = repo.report()
        self.assertEqual(code, 0)
        self.assertIn("Not measured: crap — tests failed at head", lines, lines)
        where = "Packages/Lib/Sources/Lib/Lib.swift:Lib.sign(_:)"
        self.assertEqual(row(lines, "complexity", where), ["complexity", where, "3", "3"])
        self.assertEqual([cells for cells in rows(lines) if cells[0] == "crap"], [])

    def test_failed_tests_and_missing_ios_coverage_join_both_reasons_in_one_line(self):
        repo = package_repo(self.repo.root / "p")
        repo.write("Packages/Lib/Sources/Lib/Lib.swift", LIB.replace("return -1", "return 7"))
        repo.write("App/Model.swift", "struct Model {\n  func name() -> String { \"n\" }\n}\n")
        repo.commit()
        code, lines = repo.report("--base", "main", "--branch", "feature")
        self.assertEqual(code, 0)
        self.assertEqual(
            [line for line in not_measured(lines) if "crap" in line],
            [f"Not measured: crap — tests failed at head; no iOS coverage for App/ at {repo.head()[:7]} (fetch of "
             "screenshots/feature failed)"],
        )  # fmt: skip


# A function with no branch point, and one with one `if`.
BRANCHES = textwrap.dedent(
    """\
    func straight(_ value: Int) -> Int {
      return value
    }

    func once(_ value: Int) -> Int {
      if value < 0 { return 0 }
      return value
    }
    """
)


@needs_swift
class ComplexityTests(ReportCase):
    def test_complexity_is_the_mccabe_count_of_branch_points_plus_1(self):
        self.repo.write("App/Branches.swift", BRANCHES)
        self.repo.commit()
        _, lines = self.repo.report("--codebase")
        no_branch, one_if = 1, 2
        self.assertEqual(row(lines, "complexity", "App/Branches.swift:straight(_:)")[2], str(no_branch))
        self.assertEqual(row(lines, "complexity", "App/Branches.swift:once(_:)")[2], str(one_if))


@needs_swift
class CodebaseTests(ReportCase):
    def test_the_codebase_form_finds_its_tools_with_a_minimal_path(self):
        repo = package_repo(self.repo.root / "p")
        env = {"PATH": "/usr/bin:/bin", "HOME": str(pathlib.Path.home())}
        code, lines = repo.run_script(env, "--codebase")
        self.assertEqual(code, 0, lines)
        self.assertEqual(
            [line for line in not_measured(lines) if "duplication" not in line],
            [f"Not measured: crap — no iOS coverage for App/ at {repo.head()[:7]} (fetch of coverage failed, "
             "fetch of screenshots/feature failed)"],
            lines,
        )  # fmt: skip
        sign = "Packages/Lib/Sources/Lib/Lib.swift:Lib.sign(_:)"
        self.assertEqual(row(lines, "complexity", sign), ["complexity", sign, "3"])
        # Both tests run sign(_:), so it is fully covered: its CRAP score is its complexity.
        self.assertEqual(row(lines, "crap", sign), ["crap", sign, "3.0"])
        self.assertEqual(row(lines, "complexity", "App/Model.swift:Model.name()"), ["complexity", "App/Model.swift:Model.name()", "1"])
        self.assertTrue(all(re.match(r"\d", cells[2]) for cells in rows(lines)))


# An iOS file of App with one function of complexity 3 on lines 2 to 6.
SCREEN = textwrap.dedent(
    """\
    struct Screen {
      func label(_ value: Int) -> String {
        if value < 0 { return "-" }
        if value == 0 { return "0" }
        return "+"
      }
    }
    """
)
# The same function with a third `if`: complexity 4 on lines 2 to 7.
SCREEN_3 = SCREEN.replace('    return "+"\n', '    if value > 9 { return "9" }\n    return "+"\n')
LABEL = "App/Screen.swift:Screen.label(_:)"
# complexity² × (1 − covered share)³ + complexity, with complexity 3: half covered, none, and all.
HALF, NONE, ALL = "4.1", "12.0", "3.0"


def entry(repo, path, executable, covered, commit="HEAD"):
    """A coverage.json entry for path, with the blob id of path at commit."""
    blob = repo.git("rev-parse", f"{commit}:{path}").strip()
    return {"path": path, "blob": blob, "executable": executable, "covered": covered}


def half(repo, path="App/Screen.swift", commit="HEAD"):
    """The entry of SCREEN with lines 2 and 3 of its 4 executable lines covered."""
    return entry(repo, path, [2, 3, 4, 5], [2, 3], commit)


class Origin:
    """A local bare repo as `origin` of repo, with the branches that the Screenshots job writes."""

    def __init__(self, repo):
        self.repo = repo
        self.path = repo.root.parent / f"{repo.root.name}-origin.git"
        git_files.git(repo.root.parent, "init", "-q", "--bare", str(self.path))
        repo.git("remote", "add", "origin", str(self.path))

    def publish(self, branch, files):
        """Push branch with files {name: coverage entries} to origin, as CI does."""
        with tempfile.TemporaryDirectory() as tmp:
            work = Repo(tmp)
            for name, entries in files.items():
                work.write(name, json.dumps({"files": entries}))
            work.commit()
            work.git("push", "-q", "-f", str(self.path), f"HEAD:refs/heads/{branch}")

    def screenshots(self, entries, sha=None):
        self.publish("screenshots/feature", {f"{sha or self.repo.head()}/coverage.json": entries})

    def coverage(self, files):
        self.publish("coverage", {f"{sha}.json": entries for sha, entries in files.items()})


def crap_line(lines):
    found = [line for line in not_measured(lines) if line.startswith("Not measured: crap")]
    return found[0] if found else None


def short(sha):
    return sha[:7]


@needs_swift
class IOSCodebaseTests(ReportCase):
    def setUp(self):
        super().setUp()
        self.repo.write(".claude/craft.md", "| Stacks | `App/` → `swift-ios`, `Widget/` → `swift-ios` |\n")
        self.repo.write("App/Screen.swift", SCREEN)
        self.repo.write("Widget/Tile.swift", SCREEN.replace("Screen", "Tile"))
        self.repo.commit()
        self.repo.branch()
        self.origin = Origin(self.repo)

    def test_head_coverage_on_coverage_scores_each_ios_function(self):
        self.origin.coverage({self.repo.head(): [half(self.repo)]})
        code, lines = self.repo.report("--codebase", "--branch", "feature")
        self.assertEqual(code, 0)
        self.assertEqual(row(lines, "crap", LABEL), ["crap", LABEL, HALF])
        self.assertIsNone(crap_line(lines), lines)

    def test_head_coverage_on_the_screenshots_branch_is_used_when_coverage_has_none(self):
        self.origin.screenshots([half(self.repo)])
        _, lines = self.repo.report("--codebase", "--branch", "feature")
        self.assertEqual(row(lines, "crap", LABEL), ["crap", LABEL, HALF])

    def test_a_tracked_ios_file_missing_from_the_coverage_counts_as_uncovered(self):
        self.origin.coverage({self.repo.head(): [half(self.repo)]})
        _, lines = self.repo.report("--codebase", "--branch", "feature")
        tile = "Widget/Tile.swift:Tile.label(_:)"
        self.assertEqual(row(lines, "crap", tile), ["crap", tile, NONE])

    def test_a_file_of_another_version_gets_no_row_and_is_named(self):
        stale = entry(self.repo, "Widget/Tile.swift", [2], [2]) | {"blob": "0" * 40}
        self.origin.coverage({self.repo.head(): [half(self.repo), stale]})
        _, lines = self.repo.report("--codebase", "--branch", "feature")
        self.assertIsNone(row(lines, "crap", "Widget/Tile.swift:Tile.label(_:)"))
        self.assertEqual(row(lines, "crap", LABEL), ["crap", LABEL, HALF])
        self.assertEqual(
            crap_line(lines),
            f"Not measured: crap — no iOS coverage for Widget/Tile.swift at {short(self.repo.head())} "
            "(coverage of another version)",
        )

    def test_missing_head_coverage_drops_only_the_ios_crap_rows_and_exits_0(self):
        code, lines = self.repo.report("--codebase", "--branch", "feature")
        self.assertEqual(code, 0)
        self.assertEqual([cells for cells in rows(lines) if cells[0] == "crap"], [])
        self.assertEqual(row(lines, "complexity", LABEL), ["complexity", LABEL, "3"])
        self.assertEqual(row(lines, "file length", "App/Screen.swift"), ["file length", "App/Screen.swift", "7"])
        self.assertEqual(
            crap_line(lines),
            f"Not measured: crap — no iOS coverage for App/, Widget/ at {short(self.repo.head())} "
            "(no branch coverage, no branch screenshots/feature)",
        )

    def test_a_dirty_tree_has_no_head_coverage(self):
        self.origin.coverage({self.repo.head(): [half(self.repo)]})
        self.repo.write("App/Screen.swift", SCREEN_3)
        _, lines = self.repo.report("--codebase", "--branch", "feature")
        self.assertEqual([cells for cells in rows(lines) if cells[0] == "crap"], [])
        self.assertIn("(uncommitted changes)", crap_line(lines))


@needs_swift
class IOSPullRequestTests(ReportCase):
    def setUp(self):
        super().setUp()
        self.repo.write("App/Screen.swift", SCREEN)
        self.repo.write("App/Other.swift", SCREEN.replace("Screen", "Other"))
        self.repo.write("Packages/Lib/Sources/Lib/Lib.swift", LIB)
        self.repo.commit()
        self.base = self.repo.head()
        self.repo.branch()
        self.origin = Origin(self.repo)
        self.base_coverage = [half(self.repo), half(self.repo, "App/Other.swift")]

    def report(self):
        return self.repo.report("--base", "main", "--branch", "feature")

    def test_a_touched_ios_function_has_its_base_and_head_crap(self):
        self.repo.write("App/Screen.swift", SCREEN_3)
        self.repo.commit()
        self.origin.coverage({self.base: self.base_coverage})
        self.origin.screenshots([entry(self.repo, "App/Screen.swift", [2, 3, 4, 5, 6], [])])
        code, lines = self.report()
        self.assertEqual(code, 0)
        # Head: complexity 4, no line covered: 16 + 4.
        self.assertEqual(row(lines, "crap", LABEL), ["crap", LABEL, HALF, "20.0"])
        self.assertIsNone(crap_line(lines), lines)

    def test_a_renamed_file_takes_its_base_from_the_old_path(self):
        self.repo.git("mv", "App/Screen.swift", "App/Renamed.swift")
        self.repo.write("App/Renamed.swift", SCREEN.replace('return "+"', 'return "plus"'))
        self.repo.commit()
        self.origin.coverage({self.base: self.base_coverage})
        self.origin.screenshots([entry(self.repo, "App/Renamed.swift", [2, 3, 4, 5], [2, 3, 4, 5])])
        _, lines = self.report()
        where = "App/Renamed.swift:Screen.label(_:)"
        self.assertEqual(row(lines, "crap", where), ["crap", where, HALF, ALL])

    def test_a_pr_that_touches_only_core_prints_no_ios_reason(self):
        self.repo.write("Packages/Lib/Sources/Lib/Lib.swift", LIB.replace("return 9", "return 10"))
        self.repo.commit()
        _, lines = self.report()
        self.assertNotIn("iOS", "\n".join(lines))

    def test_missing_head_coverage_drops_the_touched_rows_and_names_the_folders(self):
        self.repo.write("App/Screen.swift", SCREEN_3)
        self.repo.commit()
        self.origin.coverage({self.base: self.base_coverage})
        code, lines = self.report()
        self.assertEqual(code, 0)
        self.assertIsNone(row(lines, "crap", LABEL))
        self.assertEqual(row(lines, "complexity", LABEL), ["complexity", LABEL, "3", "4"])
        self.assertEqual(
            crap_line(lines),
            f"Not measured: crap — no iOS coverage for App/ at {short(self.repo.head())} (no branch screenshots/feature)",
        )

    def test_a_head_commit_that_is_not_pushed_yet_has_no_head_coverage(self):
        self.repo.write("App/Screen.swift", SCREEN_3)
        self.repo.commit()
        self.origin.coverage({self.base: self.base_coverage})
        self.origin.screenshots([half(self.repo, commit=self.base)], sha=self.base)
        _, lines = self.report()
        self.assertIsNone(row(lines, "crap", LABEL))
        self.assertIn("(no file on screenshots/feature)", crap_line(lines))

    def test_missing_base_coverage_keeps_the_rows_of_added_files_and_names_the_merge_base(self):
        self.repo.write("App/Screen.swift", SCREEN_3)
        self.repo.write("App/New.swift", SCREEN.replace("Screen", "New"))
        self.repo.commit()
        self.origin.coverage({"0" * 40: []})
        self.origin.screenshots([half(self.repo, "App/New.swift"), half(self.repo)])
        _, lines = self.report()
        self.assertIsNone(row(lines, "crap", LABEL))
        new = "App/New.swift:New.label(_:)"
        self.assertEqual(row(lines, "crap", new), ["crap", new, "—", HALF])
        self.assertEqual(
            crap_line(lines), f"Not measured: crap — no iOS coverage for App/ at {short(self.base)} (no file on coverage)"
        )

    def test_a_touched_file_of_another_version_is_named_and_an_untouched_one_is_not(self):
        self.repo.write("App/Screen.swift", SCREEN_3)
        self.repo.commit()
        self.origin.coverage({self.base: self.base_coverage})
        stale = [entry(self.repo, "App/Screen.swift", [2], [2]) | {"blob": "0" * 40}]
        self.origin.screenshots(stale + [entry(self.repo, "App/Other.swift", [2], [2]) | {"blob": "1" * 40}])
        _, lines = self.report()
        self.assertIsNone(row(lines, "crap", LABEL))
        self.assertEqual(
            crap_line(lines),
            f"Not measured: crap — no iOS coverage for App/Screen.swift at {short(self.repo.head())} "
            "(coverage of another version)",
        )


if __name__ == "__main__":
    unittest.main()
