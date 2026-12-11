"""Tests of .github/workflows/ci.yml and the local actions in .github/actions (CRAFT-290, CRAFT-215).
Run: python3 -m unittest discover -s scripts -p 'test_*.py'

The static tests read the workflow as text, split by its indentation, with the helpers of test_release_workflow.py.
"""

import os
import pathlib
import re
import subprocess
import tempfile
import unittest

from test_release_workflow import blocks, index_of, steps

ROOT = pathlib.Path(__file__).resolve().parent.parent
WORKFLOW = ROOT / ".github/workflows/ci.yml"
SETUP_SWIFT = ROOT / ".github/actions/setup-swift/action.yml"
SETUP_XCODE = ROOT / ".github/actions/setup-xcode/action.yml"
VERIFY = ROOT / "scripts/verify.sh"
SWIFT_CACHE_KEY = "swift-${{ runner.os }}-${{ hashFiles('.swift-version') }}"
COVERAGE = "-enableCodeCoverage YES"


class CIWorkflowTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.text = WORKFLOW.read_text()
        jobs = blocks(blocks(cls.text, 0)["jobs"], 2)
        cls.core = jobs["core-linux"]
        cls.app_ios = jobs["app-ios"]
        cls.metrics = jobs["metrics"]
        cls.screenshots = jobs["screenshots"]
        cls.steps = steps(cls.screenshots)

    def step(self, name):
        return self.steps[index_of(self.steps, f"- name: {name}\n")]

    def test_the_build_and_both_test_steps_collect_coverage(self):
        for name in ["Build for testing", "Run the UI tests", "Run the store tests"]:
            with self.subTest(step=name):
                self.assertIn(COVERAGE, self.step(name))

    def test_the_store_tests_run_after_the_ui_tests_from_the_same_build_and_never_fail_the_job(self):
        store = self.step("Run the store tests")
        self.assertLess(index_of(self.steps, "id: uitests"), index_of(self.steps, "id: storetests"))
        self.assertIn("test-without-building", store)
        self.assertIn("-only-testing:NapTimeStoreTests", store)
        self.assertIn("-derivedDataPath build/DerivedData", store)
        self.assertIn("continue-on-error: true", store)

    def test_the_coverage_export_runs_only_when_both_test_steps_succeeded(self):
        export = self.step("Export the coverage")
        self.assertIn(
            "if: steps.uitests.outcome == 'success' && steps.storetests.outcome == 'success'\n", export
        )
        self.assertIn(
            "export_coverage.py build/screenshots/coverage.json build/Screenshots.xcresult build/StoreTests.xcresult",
            export,
        )

    def test_the_coverage_goes_into_the_artifact_and_the_screenshots_branch(self):
        export = index_of(self.steps, "- name: Export the coverage\n")
        self.assertLess(export, index_of(self.steps, "- name: Upload the screenshots artifact\n"))
        self.assertLess(export, index_of(self.steps, "- name: Push the screenshots to screenshots/<branch>\n"))
        self.assertIn("path: build/screenshots\n", self.step("Upload the screenshots artifact"))

    def test_the_screenshot_push_hides_no_error(self):
        push = self.step("Push the screenshots to screenshots/<branch>")
        self.assertIn("set -euo pipefail", push)
        self.assertNotIn("|| true", push)
        self.assertNotIn("2>/dev/null", push)

    def test_core_linux_sets_up_swift_then_runs_verify_without_the_report_then_checks_the_checkout(self):
        s = steps(self.core)
        self.assertEqual(len(s), 4, s)
        self.assertIn("uses: actions/checkout@", s[0])
        self.assertEqual(s[1].strip(), "- uses: ./.github/actions/setup-swift")
        self.assertIn("- name: Verify\n", s[2])
        self.assertIn("run: scripts/verify.sh --no-report\n", s[2] + "\n")
        self.assertIn("- name: Check that verify left the checkout clean\n", s[3])
        self.assertIn("git status --porcelain", s[3])

    def test_ci_has_no_copy_of_the_verify_steps_or_the_swift_folder(self):
        for copied in ["swift format", "swift build", "swift test", "swift --version", "unittest discover",
                       ".local/share/swift"]:
            with self.subTest(text=copied):
                self.assertNotIn(copied, self.text)
        self.assertNotIn("install-swiftlint.sh", self.core)

    def test_app_ios_and_screenshots_set_up_xcode_with_the_shared_action_after_the_checkout(self):
        for name, job in [("app-ios", self.app_ios), ("screenshots", self.screenshots)]:
            with self.subTest(job=name):
                s = steps(job)
                self.assertIn("uses: actions/checkout@", s[0])
                self.assertEqual(s[1].strip(), "- uses: ./.github/actions/setup-xcode")

    def test_metrics_sets_up_swift_with_the_shared_action(self):
        s = steps(self.metrics)
        self.assertEqual(s[1].strip(), "- uses: ./.github/actions/setup-swift")
        self.assertNotIn("cloud-setup.sh", self.metrics)

    def test_only_a_failed_ui_test_fails_the_job(self):
        self.assertIn("if: steps.uitests.outcome != 'success'\n", self.step("Fail when a UI test failed"))
        self.assertNotIn("storetests", self.step("Fail when a UI test failed"))

    def test_only_a_push_to_main_with_exported_coverage_pushes_it_to_the_branch_coverage(self):
        push = self.step("Push the coverage to the branch coverage")
        self.assertIn(
            "if: github.event_name == 'push' && github.ref == 'refs/heads/main' && steps.coverage.outcome == 'success'\n",
            push,
        )
        self.assertIn('push_coverage.py build/screenshots/coverage.json --sha "$HEAD_SHA"', push)

    def test_metrics_waits_for_screenshots_runs_when_it_is_skipped_and_passes_the_head_branch(self):
        top = blocks(self.metrics, 4)
        self.assertEqual(top["needs"], "    needs: screenshots\n")
        self.assertEqual(top["if"], "    if: ${{ !cancelled() && github.event_name == 'pull_request' }}\n")
        report = steps(self.metrics)[index_of(steps(self.metrics), "metric_report.py")]
        self.assertIn("HEAD_BRANCH: ${{ github.head_ref }}", report)
        self.assertIn('--branch "$HEAD_BRANCH"', report)


def action_steps(path):
    """The steps of a local composite action, in order, as text."""
    return ["    - " + s for s in path.read_text().split("\n  steps:\n", 1)[1].split("    - ")[1:]]


class SetupSwiftActionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.steps = action_steps(SETUP_SWIFT)

    def test_the_swift_cache_key_is_only_in_setup_swift(self):
        holders = [p.relative_to(ROOT).as_posix() for p in sorted((ROOT / ".github").rglob("*.yml"))
                   if SWIFT_CACHE_KEY in p.read_text()]
        self.assertEqual(holders, [".github/actions/setup-swift/action.yml"])

    def test_it_restores_the_cache_then_installs_swift_on_every_run_then_puts_it_on_path(self):
        cache, install = self.steps
        self.assertIn("uses: actions/cache@", cache)
        self.assertIn("path: ~/.local/share/swift\n", cache)
        self.assertIn(f"key: {SWIFT_CACHE_KEY}", cache)
        # A cache hit still runs cloud-setup.sh: it does nothing when Swift is installed.
        self.assertNotIn("if:", install)
        self.assertIn("shell: bash\n", install)
        run = install.split("run: |\n", 1)[1]
        self.assertLess(run.index("bash scripts/cloud-setup.sh\n"), run.index('bash scripts/cloud-setup.sh --check >> "$GITHUB_PATH"'))


class SetupXcodeActionTests(unittest.TestCase):
    def test_it_selects_xcode_installs_the_pinned_xcodegen_then_generates_the_project(self):
        select, install, generate = action_steps(SETUP_XCODE)
        self.assertIn('run: scripts/ci-select-xcode.sh >> "$GITHUB_ENV"', select)
        run = install.split("run: |\n", 1)[1]
        self.assertLess(run.index("bash scripts/install-xcodegen.sh\n"),
                        run.index('bash scripts/install-xcodegen.sh --check >> "$GITHUB_PATH"'))
        self.assertIn("run: xcodegen generate", generate)
        for step in (select, install, generate):
            self.assertIn("shell: bash\n", step)

    def test_the_xcode_setup_is_only_in_setup_xcode(self):
        for text in ["ci-select-xcode.sh", "install-xcodegen.sh", "xcodegen generate"]:
            with self.subTest(text=text):
                holders = [p.relative_to(ROOT).as_posix() for p in sorted((ROOT / ".github").rglob("*.yml"))
                           if text in p.read_text()]
                self.assertEqual(holders, [".github/actions/setup-xcode/action.yml"])

    def test_no_brew_install_of_xcodegen(self):
        for path in sorted((ROOT / ".github").rglob("*.yml")):
            with self.subTest(path=path.name):
                self.assertNotRegex(path.read_text(), r"brew install[^\n]*xcodegen")


class PinTests(unittest.TestCase):
    """Rule **CI pins its actions and tools.** in docs/engineering.md."""

    def test_each_remote_action_names_a_commit_sha_with_its_version_in_a_comment(self):
        uses = [(p.name, line.strip()) for p in sorted((ROOT / ".github").rglob("*.yml"))
                for line in p.read_text().splitlines() if re.match(r"\s*(- )?uses: ", line)]
        remote = [(name, line) for name, line in uses if "uses: ./" not in line]
        self.assertTrue(remote)
        for name, line in remote:
            with self.subTest(file=name, line=line):
                self.assertRegex(line, r"uses: [\w.-]+/[\w.-]+@[0-9a-f]{40} # v\d+\.\d+\.\d+$")


class VerifyScriptTests(unittest.TestCase):
    def test_no_report_skips_only_the_metric_report(self):
        text = VERIFY.read_text()
        guarded = text.split('if [ "$report" = true ]; then\n', 1)[1].split("\nfi\n", 1)[0]
        self.assertEqual(guarded.strip(), 'run "Metric report" python3 scripts/metric_report.py')
        self.assertIn('--no-report) report=false ;;', text)
        self.assertEqual(text.count("run \""), text.split('if [ "$report" = true ]')[0].count("run \"") + 1)


def push_script():
    """The run script of the step that pushes the screenshots, without its YAML indentation."""
    s = steps(blocks(blocks(WORKFLOW.read_text(), 0)["jobs"], 2)["screenshots"])
    step = s[index_of(s, "- name: Push the screenshots to screenshots/<branch>\n")]
    lines = step.split("run: |", 1)[1].splitlines()[1:]
    return "\n".join(line[10:] for line in lines) + "\n"


class PushScreenshotsScriptTests(unittest.TestCase):
    """Runs the screenshot push step of ci.yml word for word, with a local bare repository in place of GitHub."""

    HEAD_SHA = "0123456789abcdef0123456789abcdef01234567"
    BRANCH = "craft-1/x"

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = pathlib.Path(tmp.name)
        self.work = self.home / "work"
        self.work.mkdir()
        self.origin = self.home / "origin.git"
        subprocess.run(["git", "init", "-q", "--bare", str(self.origin)], check=True)
        self.env = {
            "PATH": os.environ["PATH"],
            "HOME": str(self.home),
            "TMPDIR": str(self.home),
            "GIT_CONFIG_GLOBAL": os.devnull,
            "GIT_CONFIG_NOSYSTEM": "1",
            # The step pushes to github.com. Git sends that URL to the local bare repository instead.
            "GIT_CONFIG_COUNT": "1",
            "GIT_CONFIG_KEY_0": f"url.{self.origin}.insteadOf",
            "GIT_CONFIG_VALUE_0": "https://x-access-token:token@github.com/owner/repo.git",
            "TOKEN": "token",
            "GITHUB_REPOSITORY": "owner/repo",
            "GITHUB_RUN_ID": "1",
            "HEAD_SHA": self.HEAD_SHA,
            "HEAD_BRANCH": self.BRANCH,
        }

    def run_step(self):
        return subprocess.run(["bash", "-c", push_script()], cwd=self.work, env=self.env, capture_output=True, text=True)

    def pushed_files(self):
        out = subprocess.run(
            ["git", "ls-tree", "-r", "--name-only", f"refs/heads/screenshots/{self.BRANCH}"],
            cwd=self.origin, env=self.env, check=True, capture_output=True, text=True,
        ).stdout
        return out.split()

    def test_an_empty_folder_pushes_an_empty_commit(self):
        (self.work / "build/screenshots").mkdir(parents=True)
        result = self.run_step()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.pushed_files(), [])

    def test_a_missing_folder_pushes_an_empty_commit(self):
        result = self.run_step()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.pushed_files(), [])

    def test_the_files_are_pushed_under_the_head_commit(self):
        shots = self.work / "build/screenshots"
        shots.mkdir(parents=True)
        (shots / "home.png").write_bytes(b"png")
        (shots / "coverage.json").write_text("{}")
        result = self.run_step()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            sorted(self.pushed_files()), [f"{self.HEAD_SHA}/coverage.json", f"{self.HEAD_SHA}/home.png"]
        )

    def test_a_failed_copy_fails_the_step(self):
        # A plain cp without -r cannot copy a folder, for every user, root too.
        (self.work / "build/screenshots/folder").mkdir(parents=True)
        result = self.run_step()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("folder", result.stderr)


if __name__ == "__main__":
    unittest.main()
