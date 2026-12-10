"""Tests for drive_app.py, with a fake `gh` command on PATH. Run: python3 -m unittest discover -s scripts -p 'test_*.py'"""

import contextlib
import io
import json
import tempfile
import unittest

import drive_app
from test_github import fake_gh

SHA = "0123456789abcdef0123456789abcdef01234567"
BRANCH = "craft-1/some-change"
RUN_ID = 5
WORKFLOW_RUN_ID = 9
ARTIFACT_ID = 3


def ok(body):
    return 0, json.dumps(body), ""


def answers(branch_answer):
    """Fake answers for a finished Screenshots run whose artifact is not reachable, so the branch is read."""
    run = {"id": RUN_ID, "status": "completed", "conclusion": "success", "started_at": "t", "html_url": "u"}
    return {
        f"commits/{SHA}/pulls": ok([{"head": {"ref": BRANCH}}]),
        f"commits/{SHA}/check-runs": ok({"check_runs": [run]}),
        f"actions/jobs/{RUN_ID}": ok({"run_id": WORKFLOW_RUN_ID}),
        f"actions/runs/{WORKFLOW_RUN_ID}/artifacts": ok({"artifacts": [{"name": "screenshots", "id": ARTIFACT_ID}]}),
        f"actions/artifacts/{ARTIFACT_ID}/zip": (0, "not a zip", ""),
        f"contents/{SHA}": branch_answer,
    }


def run_main(branch_answer):
    """Return (exit code, output lines) of drive_app.main for one entry point."""
    output = io.StringIO()
    with tempfile.TemporaryDirectory() as out, fake_gh(answers(branch_answer)), contextlib.redirect_stdout(output):
        code = drive_app.main(["--sha", SHA, "--out", out, "--entry-points", "home"])
    return code, output.getvalue().splitlines()


class FromBranchTests(unittest.TestCase):
    def test_a_commit_with_no_folder_on_the_branch_gives_no_files(self):
        with fake_gh({"contents": (1, "", "gh: Not Found (HTTP 404)")}):
            self.assertEqual(drive_app.from_branch(SHA, BRANCH), ({}, f"branch screenshots/{BRANCH}"))

    def test_a_commit_with_no_folder_reports_each_entry_point_missing(self):
        code, lines = run_main((1, "", "gh: Not Found (HTTP 404)"))
        self.assertEqual(code, 1)
        self.assertIn("FAIL: missing entry point: home (no home.png)", lines)


class GitHubErrorTests(unittest.TestCase):
    def test_a_rate_limit_ends_the_run_with_the_github_error(self):
        code, lines = run_main((1, "", "gh: API rate limit exceeded (HTTP 403)"))
        self.assertEqual(code, 1)
        failures = [line for line in lines if line.startswith("FAIL:")]
        self.assertEqual(len(failures), 1)
        self.assertTrue(failures[0].startswith("FAIL: gh api"))
        self.assertIn("HTTP 403", failures[0])


if __name__ == "__main__":
    unittest.main()
