"""Git helpers that the scripts share: run git, name a file by its repo path, and list blob ids.

The `Screenshots` job runs it through export_coverage.py, so it is in JOB_SCRIPTS of ci_changes.py.
"""

import subprocess
from pathlib import Path


def git(cwd, *args):
    """Return the output of git. Raises subprocess.CalledProcessError, with git's stderr, when git fails."""
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout


def relative(root, name):
    """Return the repo-relative path of name, or name itself when it is outside the checkout at root."""
    try:
        return Path(name).resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return name


def is_dirty(root):
    """True when a tracked file of the checkout at root has uncommitted changes."""
    return bool(git(root, "status", "--porcelain", "--untracked-files=no").strip())


def blob_ids(root, commit, paths=()):
    """Return {repo path: git blob id} of each file of commit, or only of paths when it names some."""
    blobs = {}
    for entry in git(root, "ls-tree", "-r", "-z", commit, "--", *paths).split("\0"):
        if entry:
            info, path = entry.split("\t", 1)
            blobs[path] = info.split()[2]
    return blobs
