"""Tests of the log lines that scripts/ci_checks.py shows for a failed check (CRAFT-215). Run: python3 -m unittest discover -s scripts -p 'test_*.py'"""

import unittest

from ci_checks import failed_step_lines

VERIFY_FAIL = "verify: FAIL at step 'Test Core'"


class FailedStepLinesTests(unittest.TestCase):
    def test_a_failed_verify_shows_its_failed_step_after_the_error_lines(self):
        lines = [
            "== Test Core: swift test --package-path Packages/Core",
            "/x/Tests/CoreTests/SleepTests.swift:12: error: Expectation failed",
            "✘ Test run with 3 tests failed",
            VERIFY_FAIL,
            "##[error]Process completed with exit code 1.",
        ]
        shown = failed_step_lines(lines)
        self.assertIn(VERIFY_FAIL, shown)
        self.assertIn(lines[1], shown)
        self.assertEqual(shown[-1], lines[-1])

    def test_a_failed_verify_with_no_error_lines_shows_its_failed_step(self):
        lines = ["== Lint: swift format lint --strict --recursive .", "warning: x", VERIFY_FAIL, "##[error]Process completed with exit code 1."]
        self.assertIn(VERIFY_FAIL, failed_step_lines(lines))

    def test_lines_after_the_first_error_marker_are_left_out(self):
        lines = ["error: first", "##[error]Process completed with exit code 1.", "error: later"]
        self.assertEqual(failed_step_lines(lines), lines[:2])


if __name__ == "__main__":
    unittest.main()
