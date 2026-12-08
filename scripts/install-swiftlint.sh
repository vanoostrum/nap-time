#!/bin/bash
# Installs the SwiftLint release binary at the version in .swiftlint-version into
# ~/.local/share/swiftlint/<version>, where scripts/metric_report.py and its tests find it.
# SwiftLint runs only for the metric report, not as a lint step (swift-ios profile).
# It downloads the release asset for this platform from GitHub, checks its SHA-256, and unpacks it.
# Runs on Linux x86_64, Linux aarch64, and macOS. Runs from any folder. Safe to run again: it does
# nothing when the version is already installed.
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version="$(tr -d '[:space:]' < "$repo_dir/.swiftlint-version")"
install_dir="$HOME/.local/share/swiftlint/$version"
# The marker is written only after every step, so a stopped install never counts as done.
marker="$install_dir/.done"

# The SHA-256 of each release asset, from the GitHub release page. A new version in
# .swiftlint-version needs new values here.
case "$version/$(uname -s)/$(uname -m)" in
  0.65.1/Linux/x86_64)
    asset="swiftlint_linux_amd64.zip" sha="caeed6f4a679c35539ffaf124f6c4ab4a8416917f7d8796279dc52b74026059d" ;;
  0.65.1/Linux/aarch64)
    asset="swiftlint_linux_arm64.zip" sha="9ffa52f478e6d8eb485d37d14715ffac90abc81c58f3370d598bf75be05605f8" ;;
  0.65.1/Darwin/*)
    asset="portable_swiftlint.zip" sha="c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0" ;;
  *)
    echo "install-swiftlint: no checksum for SwiftLint $version on $(uname -s) $(uname -m)" >&2
    exit 1
    ;;
esac

if [ -f "$marker" ]; then
  echo "install-swiftlint: SwiftLint $version is installed"
  exit 0
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

echo "install-swiftlint: downloading $asset of SwiftLint $version"
curl -fsSL --retry 3 -o "$work/$asset" "https://github.com/realm/SwiftLint/releases/download/$version/$asset"
if command -v sha256sum > /dev/null; then
  actual="$(sha256sum "$work/$asset" | cut -d' ' -f1)"
else
  actual="$(shasum -a 256 "$work/$asset" | cut -d' ' -f1)"
fi
if [ "$actual" != "$sha" ]; then
  echo "install-swiftlint: SHA-256 of $asset is $actual, expected $sha" >&2
  exit 1
fi

unzip -q "$work/$asset" -d "$work/unpacked"
binary="$(find "$work/unpacked" -type f -name swiftlint | head -n 1)"
if [ -z "$binary" ]; then
  echo "install-swiftlint: $asset holds no swiftlint binary" >&2
  exit 1
fi
rm -rf "$install_dir"
mkdir -p "$install_dir"
cp "$binary" "$install_dir/swiftlint"
chmod +x "$install_dir/swiftlint"
"$install_dir/swiftlint" version
touch "$marker"
echo "install-swiftlint: installed SwiftLint $version into $install_dir"
