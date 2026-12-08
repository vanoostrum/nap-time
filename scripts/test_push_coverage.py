"""Tests for push_coverage.py against a local bare origin. Run: python3 -m unittest discover -s scripts -p 'test_*.py'"""

import contextlib
import io
import os
import pathlib
import subprocess
import tempfile
import textwrap
import unittest
from unittest import mock

from push_coverage import main

BRANCH = "coverage"
# Rejects the first push. Before it does, another job's commit lands on the branch, as when two `main`
# runs finish close together. Git forbids ref updates inside the push's quarantine, so the hook leaves it.
RACE_HOOK = textwrap.dedent(
    """\
    #!/bin/sh
    mark="$GIT_DIR/raced"
    [ -f "$mark" ] && exit 0
    touch "$mark"
    unset GIT_QUARANTINE_PATH GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
    export GIT_AUTHOR_NAME=o GIT_AUTHOR_EMAIL=o@example.com GIT_COMMITTER_NAME=o GIT_COMMITTER_EMAIL=o@example.com
    export GIT_INDEX_FILE="$GIT_DIR/race-index"
    git read-tree refs/heads/coverage
    blob=$(echo '{"files": []}' | git hash-object -w --stdin)
    git update-index --add --cacheinfo 100644,"$blob",other.json
    commit=$(git commit-tree "$(git write-tree)" -p refs/heads/coverage -m other)
    git update-ref refs/heads/coverage "$commit"
    echo "rejected once" >&2
    exit 1
    """
)
REJECT_HOOK = '#!/bin/sh\necho push >> "$GIT_DIR/pushes"\necho rejected >&2\nexit 1\n'


def git(cwd, *args):
    return subprocess.run(
        ["git", "-c", "user.name=t", "-c", "user.email=t@example.com", *args],
        cwd=cwd,
        check=True,
        capture_output=True,
        text=True,
    ).stdout


class PushCase(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = pathlib.Path(tmp.name)
        self.origin = self.tmp / "origin.git"
        git(self.tmp, "init", "-q", "--bare", "-b", "main", str(self.origin))
        self.coverage = self.tmp / "coverage.json"
        self.coverage.write_text('{"files": [{"path": "App/A.swift"}]}\n')

    def seed(self, *names):
        """Put a branch `coverage` with these files on the origin."""
        work = self.tmp / "seed"
        git(self.tmp, "init", "-q", "-b", BRANCH, str(work))
        for name in names:
            (work / name).write_text("{}\n")
        git(work, "add", "-A")
        git(work, "commit", "-q", "-m", "seed")
        git(work, "push", "-q", str(self.origin), f"HEAD:refs/heads/{BRANCH}")

    def hook(self, script):
        path = self.origin / "hooks" / "pre-receive"
        path.write_text(script)
        path.chmod(0o755)

    def push(self, sha="abc123"):
        out = io.StringIO()
        with mock.patch.dict(os.environ, {"GIT_CONFIG_GLOBAL": os.devnull}), contextlib.redirect_stdout(out):
            code = main([str(self.coverage), "--sha", sha, "--remote", str(self.origin)])
        return code, out.getvalue()

    def files(self):
        return sorted(git(self.origin, "ls-tree", "--name-only", BRANCH).split())

    def history(self):
        return git(self.origin, "rev-list", "--count", BRANCH).strip()


class PushCoverageTests(PushCase):
    def test_a_missing_branch_is_created_as_an_orphan_with_the_file(self):
        code, _ = self.push()
        self.assertEqual(code, 0)
        self.assertEqual(self.files(), ["abc123.json"])
        self.assertEqual(self.history(), "1")
        self.assertEqual(git(self.origin, "show", f"{BRANCH}:abc123.json"), self.coverage.read_text())

    def test_an_accepted_push_adds_the_file_and_keeps_the_others(self):
        self.seed("old1.json", "old2.json")
        code, _ = self.push()
        self.assertEqual(code, 0)
        self.assertEqual(self.files(), ["abc123.json", "old1.json", "old2.json"])

    def test_after_a_rejected_push_it_adds_the_file_on_top_of_the_commit_that_landed(self):
        self.seed("old.json")
        self.hook(RACE_HOOK)
        code, _ = self.push()
        self.assertEqual(code, 0)
        self.assertEqual(self.files(), ["abc123.json", "old.json", "other.json"])

    def test_after_the_fifth_rejected_push_it_warns_and_exits_0(self):
        self.seed("old.json")
        self.hook(REJECT_HOOK)
        code, out = self.push()
        self.assertEqual(code, 0)
        self.assertIn("::warning::", out)
        self.assertEqual(self.files(), ["old.json"])
        self.assertEqual(len((self.origin / "pushes").read_text().splitlines()), 5)


if __name__ == "__main__":
    unittest.main()
