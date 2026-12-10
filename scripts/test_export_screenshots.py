"""Tests for export-screenshots.py: the PNG chosen per entry point, and the failed and retried tests.

Run: python3 -m unittest discover -s scripts -p 'test_*.py'. The xcrun part runs only in the Screenshots job.
"""

import importlib
import unittest

export_screenshots = importlib.import_module("export-screenshots")
choose_attachments = export_screenshots.choose_attachments
summarize = export_screenshots.summarize

RETRIED = "HomeFlowTests/testHome()"
ALWAYS_FAILED = "SleepFlowTests/testNewSleep()"
PASSED = "ChartsFlowTests/testCharts()"


def attachment(name, exported, repetition=None, timestamp=None):
    found = {"suggestedHumanReadableName": name, "exportedFileName": exported}
    if repetition is not None:
        found["repetitionNumber"] = repetition
    if timestamp is not None:
        found["timestamp"] = timestamp
    return found


def case(identifier, *attempts):
    """A Test Case node with one Repetition child per attempt result, or only a result for one attempt."""
    node = {"nodeType": "Test Case", "nodeIdentifier": identifier, "result": attempts[-1]}
    if len(attempts) > 1:
        node["children"] = [{"nodeType": "Repetition", "result": result} for result in attempts]
    return node


class ChooseAttachmentsTests(unittest.TestCase):
    def test_a_retried_test_gives_the_png_of_its_last_attempt(self):
        first = attachment("home_0_1A2B.png", "first.png", repetition=1)
        retry = attachment("home_0_3C4D.png", "retry.png", repetition=2)
        manifest = [{"attachments": [retry, first]}]
        self.assertEqual(choose_attachments(manifest), {"home": retry})

    def test_the_later_time_wins_within_one_attempt(self):
        early = attachment("charts.png", "early.png", timestamp=100)
        late = attachment("charts.png", "late.png", timestamp=200)
        self.assertEqual(choose_attachments([{"attachments": [late, early]}]), {"charts": late})

    def test_a_name_that_is_not_an_entry_point_png_is_skipped(self):
        manifest = [{"attachments": [attachment("Screen Recording.mp4", "x.mp4"), attachment("Debug Log", "y.txt")]}]
        self.assertEqual(choose_attachments(manifest), {})

    def test_each_entry_point_gets_its_own_png(self):
        home, charts = attachment("home.png", "a.png"), attachment("charts.png", "b.png")
        self.assertEqual(choose_attachments([{"attachments": [home]}, {"attachments": [charts]}]), {"home": home, "charts": charts})


class SummarizeTests(unittest.TestCase):
    def setUp(self):
        nodes = [
            {
                "nodeType": "Test Plan",
                "children": [
                    case(RETRIED, "Failed", "Passed"),
                    case(ALWAYS_FAILED, "Failed", "Failed"),
                    case(PASSED, "Passed"),
                ],
            }
        ]
        self.result, self.lines = summarize({"result": "Failed"}, nodes)

    def test_a_test_that_passed_on_its_retry_is_retried_not_failed(self):
        self.assertEqual(self.result["retriedTests"], [RETRIED])
        self.assertNotIn(RETRIED, self.result["failedTests"])

    def test_a_test_that_failed_on_every_attempt_is_failed(self):
        self.assertEqual(self.result["failedTests"], [ALWAYS_FAILED])

    def test_the_result_comes_from_the_summary(self):
        self.assertEqual(self.result["result"], "Failed")

    def test_a_retried_test_gets_a_github_warning(self):
        warnings = [line for line in self.lines if line.startswith("::warning title=Retried UI test::")]
        self.assertEqual(len(warnings), 1)
        self.assertIn(RETRIED, warnings[0])

    def test_the_last_line_names_the_result_and_the_tests(self):
        self.assertEqual(
            self.lines[-1],
            f"result: Failed, failed tests: ['{ALWAYS_FAILED}'], retried tests: ['{RETRIED}']",
        )

    def test_with_no_test_tree_the_failures_of_the_summary_count(self):
        summary = {"result": "Failed", "testFailures": [{"testName": ALWAYS_FAILED}]}
        result, _ = summarize(summary, [])
        self.assertEqual(result, {"result": "Failed", "failedTests": [ALWAYS_FAILED], "retriedTests": []})


if __name__ == "__main__":
    unittest.main()
