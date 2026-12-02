#!/usr/bin/env bash
# Installs the gitleaks that Tools/Gitleaks/pins names (ADR 0042) into <folder>: downloads the tarball of this machine's
# build, refuses it unless its SHA-256 is the pinned one, and unpacks `gitleaks` there. Nothing is installed without the check.
# Usage: Tools/Gitleaks/install.sh <folder>
# For tests: PRESTOCV_GITLEAKS_PINS names another pins file, PRESTOCV_GITLEAKS_BASE_URL another download folder (a URL).
set -uo pipefail

TOOL_DIR="$(cd "$(dirname "$0")" && pwd)"
PINS="${PRESTOCV_GITLEAKS_PINS:-$TOOL_DIR/pins}"
BASE_URL="${PRESTOCV_GITLEAKS_BASE_URL:-https://github.com/gitleaks/gitleaks/releases/download}"

fail() { echo "gitleaks install: $*" >&2; exit 1; }

[ $# -eq 1 ] && [ -n "$1" ] || { echo "usage: Tools/Gitleaks/install.sh <folder>" >&2; exit 2; }
dest="$1"

case "$(uname -s)" in
  Darwin) os=darwin ;;
  Linux) os=linux ;;
  *) fail "no build for the system '$(uname -s)'" ;;
esac
case "$(uname -m)" in
  arm64 | aarch64) arch=arm64 ;;
  x86_64 | amd64) arch=x64 ;;
  *) fail "no build for the processor '$(uname -m)'" ;;
esac
build="${os}_${arch}"

version="$(awk '$1 == "version" { print $2 }' "$PINS")"
expected="$(awk -v build="$build" '$1 == "sha256" && $2 == build { print $3 }' "$PINS")"
[ -n "$version" ] || fail "no version in $PINS"
[ -n "$expected" ] || fail "no checksum for $build in $PINS"

work="$(mktemp -d)" || fail "cannot create a temporary folder"
trap 'rm -rf "$work"' EXIT
tarball="gitleaks_${version}_${build}.tar.gz"
# https only; the tests name a folder of files instead, and then file is allowed too.
proto='=https'
[ -z "${PRESTOCV_GITLEAKS_BASE_URL:-}" ] || proto='=https,file'
curl --proto "$proto" --tlsv1.2 -fsSL --retry 3 -o "$work/$tarball" "$BASE_URL/v$version/$tarball" || fail "cannot download $BASE_URL/v$version/$tarball"

if command -v sha256sum > /dev/null 2>&1; then
  actual="$(sha256sum "$work/$tarball" | awk '{ print $1 }')"
else
  actual="$(shasum -a 256 "$work/$tarball" | awk '{ print $1 }')"
fi
[ "$actual" = "$expected" ] || fail "$tarball has SHA-256 $actual, the pin is $expected: not installed"

mkdir -p "$dest" || fail "cannot create $dest"
tar -xzf "$work/$tarball" -C "$work" gitleaks || fail "cannot unpack gitleaks from $tarball"
# install writes a new file and replaces the destination, where cp would write through a symlink there.
install -m 755 "$work/gitleaks" "$dest/gitleaks" || fail "cannot write $dest/gitleaks"
echo "gitleaks install: gitleaks $version installed in $dest"
