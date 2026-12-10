#!/usr/bin/env python3
"""Exports the `<entry point>.png` attachments of a UI test result bundle into one folder.

CI only. Usage: export-screenshots.py <bundle.xcresult> <output dir>
When a test ran more than once (a retry), each PNG comes from its last attempt.
Also writes test-summary.json with the result, the tests that failed on every attempt (`failedTests`),
and the tests that passed only on a retry (`retriedTests`). Each retried test gets a GitHub warning annotation.
"""

import json
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

# Xcode adds a suffix such as `_0_<UUID>` to the name that the test gave.
ATTACHMENT_NAME = re.compile(r"^(?P<entry>[a-z0-9-]+?)(?:\.png)?(?:_\d+_[0-9A-Fa-f-]+)?\.png$")


def choose_attachments(manifest):
    """Return {entry point: attachment} from the manifest of `xcresulttool export attachments`.

    The attachment of the last attempt wins: the highest repetition, then the latest time.
    """
    chosen = {}
    for test in manifest:
        for attachment in test.get("attachments", []):
            match = ATTACHMENT_NAME.match(attachment.get("suggestedHumanReadableName", ""))
            if not match:
                continue
            order = (attachment.get("repetitionNumber") or 0, attachment.get("timestamp") or 0)
            if match["entry"] not in chosen or order > chosen[match["entry"]][0]:
                chosen[match["entry"]] = (order, attachment)
    return {entry: attachment for entry, (order, attachment) in chosen.items()}


def test_cases(nodes):
    """Every node of type "Test Case" in the tree of `xcresulttool get test-results tests`."""
    for node in nodes:
        if node.get("nodeType") == "Test Case":
            yield node
        else:
            yield from test_cases(node.get("children", []))


def attempt_results(case):
    """The result of each attempt of a test case: the "Repetition" children, or the case itself."""
    runs = [c["result"] for c in case.get("children", []) if c.get("nodeType") == "Repetition" and "result" in c]
    return runs or [case.get("result")]


def summarize(summary, test_nodes):
    """Return (the content of test-summary.json, the lines to print), from the summary and the test tree.

    A test that failed on every attempt is in `failedTests`. A test that failed and then passed on a retry is
    in `retriedTests`, with a GitHub warning line.
    """
    failed, retried, lines = set(), set(), []
    cases = list(test_cases(test_nodes))
    if not cases:
        # No test tree, for example after a crash before the first test: use the failures of the summary.
        failed = {f.get("testName", "?") for f in summary.get("testFailures", [])}
    for case in cases:
        name = case.get("nodeIdentifier") or case.get("name", "?")
        results = attempt_results(case)
        if len(results) > 1:
            lines.append(f"{name}: {case.get('result')}, attempts: {', '.join(map(str, results))}")
        if all(r == "Failed" for r in results):
            failed.add(name)
        elif "Failed" in results:
            retried.add(name)
            lines.append(f"::warning title=Retried UI test::{name} failed, then passed on its retry ({', '.join(results)})")
    result = {"result": summary.get("result"), "failedTests": sorted(failed), "retriedTests": sorted(retried)}
    lines.append(f"result: {result['result']}, failed tests: {result['failedTests']}, retried tests: {result['retriedTests']}")
    return result, lines


def xcresult(bundle, *args):
    return json.loads(
        subprocess.run(
            ["xcrun", "xcresulttool", "get", "test-results", *args, "--path", str(bundle), "--compact"],
            check=True,
            capture_output=True,
            text=True,
        ).stdout
    )


def export_screenshots(bundle, out):
    """Copy the chosen PNG of each entry point from the bundle to out/<entry point>.png."""
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(
            ["xcrun", "xcresulttool", "export", "attachments", "--path", str(bundle), "--output-path", tmp],
            check=True,
        )
        manifest = json.loads((pathlib.Path(tmp) / "manifest.json").read_text())
        for entry, attachment in sorted(choose_attachments(manifest).items()):
            target = out / f"{entry}.png"
            shutil.copyfile(pathlib.Path(tmp) / attachment["exportedFileName"], target)
            repetition = attachment.get("repetitionNumber") or 0
            print(f"{attachment['suggestedHumanReadableName']} (repetition {repetition}) -> {target.name}")


def main(argv):
    bundle, out = pathlib.Path(argv[0]), pathlib.Path(argv[1])
    out.mkdir(parents=True, exist_ok=True)
    if not bundle.exists():
        print(f"No result bundle at {bundle}", file=sys.stderr)
        return 0
    export_screenshots(bundle, out)
    result, lines = summarize(xcresult(bundle, "summary"), xcresult(bundle, "tests").get("testNodes", []))
    (out / "test-summary.json").write_text(json.dumps(result, indent=2) + "\n")
    for line in lines:
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
