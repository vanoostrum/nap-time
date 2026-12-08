"""A static test of the coverage steps of .github/workflows/ci.yml (CRAFT-290). Run: python3 -m unittest discover -s scripts -p 'test_*.py'

It reads the workflow as text, split by its indentation, with the helpers of test_release_workflow.py.
"""

import pathlib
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
        self.assertIn('cp build/screenshots/* "$dir/$HEAD_SHA/"', self.step("Push the screenshots to screenshots/<branch>"))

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


if __name__ == "__main__":
    unittest.main()
