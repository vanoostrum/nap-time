"""A static test of the coverage steps of .github/workflows/ci.yml (CRAFT-290). Run: python3 -m unittest discover -s scripts -p 'test_*.py'

It reads the workflow as text, split by its indentation, with the helpers of test_release_workflow.py.
"""

import os
import pathlib
import subprocess
import tempfile
import unittest

from test_release_workflow import blocks, index_of, steps

WORKFLOW = pathlib.Path(__file__).resolve().parent.parent / ".github/workflows/ci.yml"
COVERAGE = "-enableCodeCoverage YES"


class CIWorkflowTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        jobs = blocks(blocks(WORKFLOW.read_text(), 0)["jobs"], 2)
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
