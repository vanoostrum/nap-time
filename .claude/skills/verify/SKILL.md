---
name: verify
description: Verify Nap Time as the required checks do. Installs SwiftLint, lints, builds, and tests Core, tests the scripts, and prints the metric report, in this session, then waits for the CI checks Core (Linux), App (iOS), and Screenshots on the PR, and prints the metric report again. Use before every commit of a craft build, and when asked to verify.
---

# verify

The cloud agents run on Linux, with no Xcode. So this skill checks what Linux can check, and CI checks the rest.

## 1. In this session

Run:

```bash
scripts/verify.sh
```

It runs from any folder. It runs, in order, and stops at the first failed step:

0. On Linux only: `Install Swift`. When `swift` is missing or is not the version in `.swift-version`, it runs `bash scripts/cloud-setup.sh`, which installs that version. The first verify in a new cloud session does this and takes a few minutes longer. When Swift is right, the step does not run.
1. `Swift version`: `swift --version`. On Linux, it must print the version in `.swift-version`. On macOS, Swift comes with Xcode, and the step only prints it.
2. `Install SwiftLint`: `bash scripts/install-swiftlint.sh` installs the SwiftLint version in `.swiftlint-version` into `~/.local/share/swiftlint/<version>`, where the script tests and the metric report find it.
3. The lint: `swift format lint --strict --recursive .`. To fix the format, run `swift format -i --recursive <paths>`.
4. `swift build --package-path Packages/Core`.
5. `swift test --package-path Packages/Core`.
6. `Test the change script`: `python3 -m unittest discover -s scripts -p 'test_*.py'`. These tests check the scripts in `scripts/`: `ci_changes.py`, which decides if the `Screenshots` job runs on a PR, `export_coverage.py` and `push_coverage.py`, which write and save the iOS coverage, the metric report, and the project rules in `docs/engineering.md`. `Core (Linux)` runs the same step.
7. `Metric report`: runs `python3 scripts/metric_report.py`. It prints the PR form against `origin/main`. `--codebase` prints the codebase form, which `craft:review scope=codebase` asks for: after `scripts/verify.sh` has installed the tools, run `python3 scripts/metric_report.py --codebase` from any shell. A tool that cannot run gives a `Not measured:` line, not a failure. Before CI has run, the report has a `Not measured: crap` line when the PR touches App, Store, or Widget code.

It ends with `verify: PASS`, or with `verify: FAIL at step '<step>'` after that step's output.

## 2. On a pull request

The code in `App`, `Widget`, `Store`, `StoreTests`, and `UITests` builds only on macOS. After you push to a branch with an open PR, run:

```bash
python3 scripts/ci_checks.py "Core (Linux)" "App (iOS)" "Screenshots"
```

It finds the head commit of the PR of the current branch (or use `--pr N` or `--sha SHA`). It checks every 30 seconds until the three checks are done, for at most 45 minutes (`--timeout`). It prints `PASS`, or `FAIL` with the check, the URL, the first failed step, and the error lines of its job log. If the job log is not reachable, it prints the check's annotations.

When it prints `PASS`, run `python3 scripts/metric_report.py` again: its report now scores App, Store, and Widget with the coverage of the `Screenshots` run. Return that report.

## Result

Return pass or fail, and the metric report from section 2, or from step 7 when section 2 did not run. For a fail, return the step and the error lines, and the file if the error names one.
