"""GitHub helpers that the agent scripts share: the repo name, `gh api` with retries, and the PR head lookup.

Only ci_checks.py and drive_app.py import it. They run in agent sessions, not in a CI job.
"""

import json
import re
import subprocess
import sys
import time
from pathlib import Path

import git_files

REPO = "vanoostrum/nap-time"


class NotFound(RuntimeError):
    """`gh api` answered HTTP 404."""


def gh(path, raw=False):
    """Calls `gh api`, with up to 3 tries for a network error or a 5xx answer.

    Raises NotFound for an HTTP 404 answer, and RuntimeError with GitHub's error text for any other failure.
    """
    args = ["gh", "api", path]
    if raw:
        args[2:2] = ["-H", "Accept: application/vnd.github.raw"]
    for attempt in range(3):
        result = subprocess.run(args, capture_output=True)
        error = result.stderr.decode(errors="replace").strip()
        if result.returncode == 0 or not re.search(r"HTTP 5\d\d|timeout|connection", error, re.IGNORECASE):
            break
        time.sleep(5 * (attempt + 1))
    if result.returncode != 0:
        failure = NotFound if "HTTP 404" in error else RuntimeError
        raise failure(f"gh api {path}: {error}")
    return result.stdout if raw else json.loads(result.stdout)


def pull_head(pr=None):
    """Return (head sha, head branch) of PR number pr, or of the open PR of the current branch.

    Exits with a FAIL line when the current branch has no open PR.
    """
    if pr:
        head = gh(f"repos/{REPO}/pulls/{pr}")["head"]
        return head["sha"], head["ref"]
    branch = git_files.git(Path.cwd(), "branch", "--show-current").strip()
    owner = REPO.split("/")[0]
    pulls = gh(f"repos/{REPO}/pulls?head={owner}:{branch}&state=open")
    if not pulls:
        sys.exit(f"FAIL: no open PR for branch {branch}. Pass --sha or --pr.")
    return pulls[0]["head"]["sha"], pulls[0]["head"]["ref"]
