#!/usr/bin/env python3
"""Adds coverage.json of a `main` commit as `<sha>.json` to the branch `coverage` (ADR 0012).

CI only. Usage: push_coverage.py <coverage.json> --sha SHA --remote URL
The branch keeps one file per commit of `main`, so the metric report finds the coverage of a PR's merge
base. The script never force-pushes. When the branch is missing, it creates it as an orphan branch. After a
rejected push, it fetches the branch again, adds the file again, and retries. After the fifth rejected push,
it prints a GitHub warning and exits 0, so the job stays green.
"""

import argparse
import pathlib
import shutil
import subprocess
import sys
import tempfile

BRANCH = "coverage"
ATTEMPTS = 5
BOT = ["-c", "user.name=github-actions[bot]", "-c", "user.email=41898282+github-actions[bot]@users.noreply.github.com"]


def git(cwd, *args, check=True):
    return subprocess.run(["git", *BOT, *args], cwd=cwd, check=check, capture_output=True, text=True)


def attempt(coverage, sha, remote):
    """Add the file on top of the branch as the remote has it now, and push. Return git's error, or None."""
    with tempfile.TemporaryDirectory() as tmp:
        work = pathlib.Path(tmp)
        git(work, "init", "-q", "-b", BRANCH)
        # A failed fetch leaves an empty orphan branch. If the branch exists after all, the push is rejected.
        if git(work, "fetch", "-q", "--depth", "1", remote, f"refs/heads/{BRANCH}", check=False).returncode == 0:
            git(work, "reset", "-q", "--hard", "FETCH_HEAD")
        shutil.copyfile(coverage, work / f"{sha}.json")
        git(work, "add", f"{sha}.json")
        git(work, "commit", "-q", "--allow-empty", "-m", f"Coverage for {sha}")
        push = git(work, "push", "-q", remote, f"HEAD:refs/heads/{BRANCH}", check=False)
        return None if push.returncode == 0 else push.stderr.strip()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("coverage", type=pathlib.Path)
    parser.add_argument("--sha", required=True)
    parser.add_argument("--remote", required=True)
    args = parser.parse_args(argv)
    for number in range(1, ATTEMPTS + 1):
        error = attempt(args.coverage, args.sha, args.remote)
        if error is None:
            print(f"Pushed {args.sha}.json to {BRANCH}")
            return 0
        first = error.splitlines()[0] if error else "no output"
        print(f"Push {number} of {ATTEMPTS} to {BRANCH} was rejected: {first}")
    print(f"::warning::The coverage of {args.sha} is not on {BRANCH}: {ATTEMPTS} pushes were rejected.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
