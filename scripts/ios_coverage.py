"""Reads the iOS coverage of a commit for the metric report, through git (ADR 0012).

The `Screenshots` CI job writes `coverage.json` for App, Store, and Widget: one entry per tracked Swift file,
with its git blob id, its executable lines, and its covered lines. It puts the file at
`<head sha>/coverage.json` on the branch `screenshots/<branch>`, and on `main` also as `<sha>.json` on the
branch `coverage`. A file's coverage counts only when its blob id matches the file at the measured commit,
because a PR run builds the merge commit, not the head. A function's CRAP score uses the covered share of
the executable lines in its body, here and for the `swift test` coverage of the packages.
"""

import json
import subprocess

COVERAGE = "coverage"
STALE = "coverage of another version"


def git(root, *args):
    return subprocess.run(["git", *args], cwd=root, capture_output=True, text=True, check=False)


def load(root, branch, name):
    """Return (coverage data, None) from file name on origin/<branch>, or (None, the reason it is missing)."""
    ref = f"refs/remotes/origin/{branch}"
    fetch = git(root, "fetch", "--quiet", "origin", f"+refs/heads/{branch}:{ref}")
    if fetch.returncode != 0:
        missing = "couldn't find remote ref" in fetch.stderr
        return None, f"no branch {branch}" if missing else f"fetch of {branch} failed"
    show = git(root, "show", f"{ref}:{name}")
    if show.returncode != 0:
        return None, f"no file on {branch}"
    try:
        data = json.loads(show.stdout)
    except json.JSONDecodeError:
        data = None
    if not isinstance(data, dict) or not isinstance(data.get("files"), list):
        return None, f"unreadable file on {branch}"
    return data, None


def head_coverage(root, branch, codebase):
    """Return (data, reason) for HEAD: from `coverage` first in the codebase form, then from screenshots/<branch>."""
    if git(root, "status", "--porcelain", "--untracked-files=no").stdout.strip():
        return None, "uncommitted changes"
    sha = git(root, "rev-parse", "HEAD").stdout.strip()
    reasons = []
    if codebase:
        data, why = load(root, COVERAGE, f"{sha}.json")
        if data is not None:
            return data, None
        reasons.append(why)
    data, why = load(root, f"screenshots/{branch}", f"{sha}/coverage.json")
    return (data, None) if data is not None else (None, ", ".join([*reasons, why]))


def base_coverage(root, commit):
    """Return (data, reason) for a commit of `main`, from the branch `coverage`."""
    return load(root, COVERAGE, f"{commit}.json")


def matched_lines(root, commit, files, data):
    """Return ({file: {line: covered}, or None when no line ran}, [files whose coverage is of another version]).

    A file that the coverage does not hold ran in no test: none of its lines ran.
    """
    entries = {entry.get("path"): entry for entry in data["files"]}
    blobs = {}
    for line in git(root, "ls-tree", "-r", "-z", commit, "--", *files).stdout.split("\0"):
        if line:
            info, path = line.split("\t", 1)
            blobs[path] = info.split()[2]
    lines, stale = {}, []
    for path in files:
        entry = entries.get(path)
        if entry is None:
            lines[path] = None
        elif entry.get("blob") != blobs.get(path):
            stale.append(path)
        else:
            covered = set(entry.get("covered", []))
            lines[path] = {n: n in covered for n in entry.get("executable", [])}
    return lines, stale


def set_crap(functions, lines):
    """Set the CRAP score of each function from {line: covered} of its file, or None when no line ran."""
    for function in functions:
        span = [lines[n] for n in range(function.line, function.end + 1) if n in lines] if lines else []
        share = sum(span) / len(span) if span else 0.0 if lines is None else 1.0
        function.crap = function.complexity**2 * (1 - share) ** 3 + function.complexity


def score(root, commit, files, coverage, tree):
    """Score the iOS files with coverage = (data, reason) of commit. Return the `Not measured: crap` reasons."""
    data, why = coverage
    if data is None:
        return [reason(folders(files), commit, why)]
    lines, stale = matched_lines(root, commit, files, data)
    for path, covered in lines.items():
        set_crap(tree.functions[path], covered)
        tree.crap_files.add(path)
    return [reason(stale, commit, STALE)] if stale else []


def folders(files):
    return sorted({path.split("/")[0] + "/" for path in files})


def reason(names, commit, why):
    return f"no iOS coverage for {', '.join(names)} at {commit[:7]} ({why})"
