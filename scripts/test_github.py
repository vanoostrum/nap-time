"""Tests for github.py, with a fake `gh` command on PATH. Run: python3 -m unittest discover -s scripts -p 'test_*.py'"""

import contextlib
import json
import os
import pathlib
import tempfile
import textwrap
import unittest
from unittest import mock

import github
from test_metric_report import Repo

BRANCH = "craft-1/some-change"
HEAD_SHA = "0123456789abcdef0123456789abcdef01234567"


@contextlib.contextmanager
def fake_gh(answers):
    """Put a fake `gh` first on PATH. answers maps a part of the API path to (exit code, stdout, stderr).

    The fake writes each path it gets to calls.log in its folder, and yields that log's path.
    """
    with tempfile.TemporaryDirectory() as folder:
        folder = pathlib.Path(folder)
        (folder / "answers.json").write_text(json.dumps(answers))
        script = folder / "gh"
        script.write_text(
            textwrap.dedent(
                f"""\
                #!/usr/bin/env python3
                import json, sys
                path = sys.argv[-1]
                with open({str(folder / "calls.log")!r}, "a") as log:
                    log.write(path + "\\n")
                answers = json.load(open({str(folder / "answers.json")!r}))
                for part, (code, out, err) in answers.items():
                    if part in path:
                        sys.stdout.write(out)
                        sys.stderr.write(err)
                        sys.exit(code)
                sys.stderr.write("gh: no fake answer (HTTP 404)")
                sys.exit(1)
                """
            )
        )
        script.chmod(0o755)
        with mock.patch.dict(os.environ, {"PATH": f"{folder}{os.pathsep}{os.environ['PATH']}"}):
            yield folder / "calls.log"


def calls(log):
    return log.read_text().splitlines() if log.exists() else []


class GhTests(unittest.TestCase):
    def test_a_json_answer_is_parsed(self):
        with fake_gh({"pulls/7": (0, json.dumps({"number": 7}), "")}):
            self.assertEqual(github.gh("repos/o/r/pulls/7"), {"number": 7})

    def test_a_raw_answer_is_bytes(self):
        with fake_gh({"logs": (0, "line one\n", "")}):
            self.assertEqual(github.gh("repos/o/r/actions/jobs/1/logs", raw=True), b"line one\n")

    def test_http_404_raises_not_found(self):
        with fake_gh({"contents": (1, "", "gh: Not Found (HTTP 404)")}):
            with self.assertRaises(github.NotFound) as raised:
                github.gh("repos/o/r/contents/x")
        self.assertIn("HTTP 404", str(raised.exception))

    def test_http_403_raises_a_runtime_error_with_the_github_error(self):
        with fake_gh({"contents": (1, "", "gh: API rate limit exceeded (HTTP 403)")}):
            with self.assertRaises(RuntimeError) as raised:
                github.gh("repos/o/r/contents/x")
        self.assertNotIsInstance(raised.exception, github.NotFound)
        self.assertIn("HTTP 403", str(raised.exception))
        self.assertTrue(str(raised.exception).startswith("gh api repos/o/r/contents/x:"))

    def test_http_502_is_tried_three_times(self):
        tries = 3
        with fake_gh({"pulls": (1, "", "gh: Bad Gateway (HTTP 502)")}) as log, mock.patch("time.sleep") as sleep:
            with self.assertRaises(RuntimeError):
                github.gh("repos/o/r/pulls")
            self.assertEqual(len(calls(log)), tries)
        self.assertEqual(sleep.call_count, tries)

    def test_http_403_is_not_tried_again(self):
        with fake_gh({"pulls": (1, "", "gh: Forbidden (HTTP 403)")}) as log, mock.patch("time.sleep"):
            with self.assertRaises(RuntimeError):
                github.gh("repos/o/r/pulls")
            self.assertEqual(len(calls(log)), 1)


class PullHeadTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        repo = Repo(folder.name)
        repo.commit("base")
        repo.git("checkout", "-q", "-b", BRANCH)
        cwd = os.getcwd()
        os.chdir(folder.name)
        self.addCleanup(os.chdir, cwd)

    def test_a_pr_number_gives_its_head(self):
        pull = {"head": {"sha": HEAD_SHA, "ref": BRANCH}}
        with fake_gh({"pulls/12": (0, json.dumps(pull), "")}):
            self.assertEqual(github.pull_head(12), (HEAD_SHA, BRANCH))

    def test_without_a_number_the_open_pr_of_the_current_branch_gives_its_head(self):
        pulls = [{"head": {"sha": HEAD_SHA, "ref": BRANCH}}]
        owner = github.REPO.split("/")[0]
        with fake_gh({f"head={owner}:{BRANCH}&state=open": (0, json.dumps(pulls), "")}):
            self.assertEqual(github.pull_head(), (HEAD_SHA, BRANCH))

    def test_a_branch_with_no_open_pr_exits_with_a_fail_line(self):
        with fake_gh({"state=open": (0, "[]", "")}):
            with self.assertRaises(SystemExit) as raised:
                github.pull_head()
        self.assertEqual(str(raised.exception.code), f"FAIL: no open PR for branch {BRANCH}. Pass --sha or --pr.")


if __name__ == "__main__":
    unittest.main()
