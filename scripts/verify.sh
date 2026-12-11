#!/bin/bash
# Local verify for Nap Time: install SwiftLint, lint, build and test Core, test the scripts, then print the metric report. Runs on Linux and macOS.
# On Linux, it first installs the Swift version in .swift-version when Swift is missing or wrong.
# Prints the first failed step.
# Usage: scripts/verify.sh [--no-report]. `--no-report` skips the metric report, for `Core (Linux)`.
set -uo pipefail
cd "$(dirname "$0")/.."

report=true
case "${1:-}" in
  "") ;;
  --no-report) report=false ;;
  *)
    echo "Usage: scripts/verify.sh [--no-report]" >&2
    exit 2
    ;;
esac

run() {
  local name="$1"
  shift
  echo "== $name: $*"
  if ! "$@"; then
    echo "verify: FAIL at step '$name'"
    exit 1
  fi
}

version="$(tr -d '[:space:]' < .swift-version)"

# Swift is at the right version when it prints "Swift version <v>", with no more digits or dots
# after <v>, and `cloud-setup.sh --check` finds <v> installed.
swift_is_right() {
  local out
  out="$(swift --version 2>&1)" || return 1
  bash scripts/cloud-setup.sh --check > /dev/null \
    && grep -Eq "Swift version ${version//./\\.}([^0-9.]|$)" <<< "$out"
}

check_swift() {
  swift --version || return 1
  if ! swift_is_right; then
    echo "verify: need Swift $version from scripts/cloud-setup.sh"
    return 1
  fi
}

if [ "$(uname -s)" = "Linux" ]; then
  if ! swift_is_right; then
    run "Install Swift" bash scripts/cloud-setup.sh
    export PATH="$(bash scripts/cloud-setup.sh --check):$PATH"
  fi
  run "Swift version" check_swift
else
  run "Swift version" swift --version
fi
run "Install SwiftLint" bash scripts/install-swiftlint.sh
run "Lint" swift format lint --strict --recursive .
run "Build Core" swift build --package-path Packages/Core
run "Test Core" swift test --package-path Packages/Core
run "Test the scripts" env PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s scripts -p 'test_*.py'
if [ "$report" = true ]; then
  run "Metric report" python3 scripts/metric_report.py
fi
echo "verify: PASS"
