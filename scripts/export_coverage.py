#!/usr/bin/env python3
"""Writes coverage.json from the xccov archives of one or more test result bundles (ADR 0012).

CI only. Usage: export_coverage.py <output coverage.json> <bundle.xcresult>...
Run it from the checkout. It reads each bundle with `xcrun xccov view --archive --json`, and writes one
entry for each Swift file that xccov reports and git tracks: its repo-relative path, its git blob id, its
executable lines, and its covered lines. A line is covered when it ran in any bundle. Paths outside the
checkout, and untracked or generated files, are left out.
"""

import argparse
import json
import pathlib
import subprocess
import sys

from git_files import blob_ids, git, relative


def archive(bundle):
    """{absolute path: [line entries]} of one bundle, from xccov."""
    out = subprocess.run(
        ["xcrun", "xccov", "view", "--archive", "--json", str(bundle)], check=True, capture_output=True, text=True
    ).stdout
    return json.loads(out)


def merge(root, blobs, archives):
    """The coverage.json entries of the tracked files in the archives, sorted by path."""
    executable, covered = {}, {}
    for files in archives:
        for name, entries in files.items():
            # A path outside the checkout stays absolute, so it is not in blobs either.
            path = relative(root, name)
            if not path.endswith(".swift") or path not in blobs:
                continue
            for entry in entries:
                if entry.get("isExecutable"):
                    executable.setdefault(path, set()).add(entry["line"])
                    if entry.get("executionCount", 0) > 0:
                        covered.setdefault(path, set()).add(entry["line"])
    return [
        {
            "path": path,
            "blob": blobs[path],
            "executable": sorted(executable[path]),
            "covered": sorted(covered.get(path, ())),
        }
        for path in sorted(executable)
    ]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("output", type=pathlib.Path)
    parser.add_argument("bundles", nargs="+", type=pathlib.Path)
    args = parser.parse_args(argv)
    root = pathlib.Path(git(pathlib.Path.cwd(), "rev-parse", "--show-toplevel").strip())
    files = merge(root, blob_ids(root, "HEAD"), [archive(bundle) for bundle in args.bundles])
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps({"files": files}, indent=1) + "\n")
    print(f"Wrote the coverage of {len(files)} files to {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
