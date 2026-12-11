#!/bin/bash
# Installs the XcodeGen release in .xcodegen-version into ~/.local/share/xcodegen/<version>, and checks its SHA-256.
# CI and Release only. Theo's Mac installs XcodeGen with brew (CLAUDE.md).
# It downloads the release asset xcodegen.zip from GitHub, checks its SHA-256, and unpacks it with its share/
# folder of setting presets, which xcodegen finds next to its bin/ folder. Runs from any folder. Safe to run again:
# it does nothing when the version is already installed.
#
# `scripts/install-xcodegen.sh --check` prints the bin folder of the installed XcodeGen and exits 0, or exits 1
# when that version is not installed. It changes nothing.
#
# Test-only environment variable:
#   XCODEGEN_URL=<url>   replaces the download URL of xcodegen.zip.
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version="$(tr -d '[:space:]' < "$repo_dir/.xcodegen-version")"
install_dir="$HOME/.local/share/xcodegen/$version"
# The marker is written only after every step, so a stopped install never counts as done.
marker="$install_dir/.done"

if [ "${1:-}" = "--check" ]; then
  [ -f "$marker" ] || exit 1
  echo "$install_dir/bin"
  exit 0
fi

# The digest that GitHub publishes for the asset xcodegen.zip of each release. A new version in
# .xcodegen-version needs a new value here.
case "$version" in
  2.49.1) sha="85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b" ;;
  *)
    echo "install-xcodegen: no checksum for XcodeGen $version" >&2
    exit 1
    ;;
esac
url="${XCODEGEN_URL:-https://github.com/yonaskolb/XcodeGen/releases/download/$version/xcodegen.zip}"

if [ -f "$marker" ]; then
  echo "install-xcodegen: XcodeGen $version is installed"
  exit 0
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

echo "install-xcodegen: downloading xcodegen.zip of XcodeGen $version"
if ! curl -fsSL --retry 3 -o "$work/xcodegen.zip" "$url"; then
  echo "install-xcodegen: download of $url failed" >&2
  exit 1
fi
if command -v sha256sum > /dev/null; then
  actual="$(sha256sum "$work/xcodegen.zip" | cut -d' ' -f1)"
else
  actual="$(shasum -a 256 "$work/xcodegen.zip" | cut -d' ' -f1)"
fi
if [ "$actual" != "$sha" ]; then
  echo "install-xcodegen: SHA-256 of xcodegen.zip is $actual, expected $sha" >&2
  exit 1
fi

unzip -q "$work/xcodegen.zip" -d "$work/unpacked"
if [ ! -x "$work/unpacked/xcodegen/bin/xcodegen" ] || [ ! -d "$work/unpacked/xcodegen/share/xcodegen" ]; then
  echo "install-xcodegen: xcodegen.zip holds no xcodegen/bin/xcodegen and xcodegen/share/xcodegen" >&2
  exit 1
fi
rm -rf "$install_dir"
mkdir -p "$install_dir"
cp -R "$work/unpacked/xcodegen/bin" "$work/unpacked/xcodegen/share" "$install_dir/"
"$install_dir/bin/xcodegen" --version
touch "$marker"
echo "install-xcodegen: installed XcodeGen $version into $install_dir"
