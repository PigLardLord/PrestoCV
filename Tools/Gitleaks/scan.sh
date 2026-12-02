#!/usr/bin/env bash
# The wider secret scan (ADR 0042): gitleaks, pinned in Tools/Gitleaks/pins, over the commits a push would send or over the
# whole history. It prints `<file>:<line> <rule> <commit>` for each finding, never the secret.
# Usage: Tools/Gitleaks/scan.sh --push <remote>   (git's pre-push lines on standard input)
#        Tools/Gitleaks/scan.sh --history
# Exit status: 0 clean, 1 findings, 2 cannot run (a check that cannot run must not pass in silence).
# Set PRESTOCV_GITLEAKS to the gitleaks to run; otherwise the one on the PATH. Tools/Gitleaks/install.sh installs the pinned one.
set -uo pipefail

TOOL_DIR="$(cd "$(dirname "$0")" && pwd)"
HEX40='^[0-9a-f]{40}$'
HEX64='^[0-9a-f]{64}$'
ZEROS='^0+$'
REMOTE_NAME='^[A-Za-z0-9._/-]+$'

fail() { echo "gitleaks scan: $*" >&2; exit 2; }

usage="usage: Tools/Gitleaks/scan.sh --push <remote> < pre-push lines | Tools/Gitleaks/scan.sh --history"
mode="${1:-}"
case "$mode" in
  --push) [ $# -eq 2 ] || fail "$usage"; remote="$2" ;;
  --history) [ $# -eq 1 ] || fail "$usage" ;;
  *) fail "$usage" ;;
esac

# A variable that gitleaks reads, or a repository's own configuration, must not replace the rules.
unset GITLEAKS_CONFIG GITLEAKS_CONFIG_TOML

pinned="$(awk '$1 == "version" { print $2 }' "$TOOL_DIR/pins")"
[ -n "$pinned" ] || fail "no version in $TOOL_DIR/pins"
bin="${PRESTOCV_GITLEAKS:-gitleaks}"
how="install gitleaks $pinned with 'Tools/Gitleaks/install.sh <folder>' and put that folder on the PATH, or set PRESTOCV_GITLEAKS to the program"
command -v "$bin" > /dev/null 2>&1 || fail "gitleaks is not installed: $how"
found="$("$bin" version 2> /dev/null | head -n 1)"
found="${found#v}"
[ "$found" = "$pinned" ] || fail "gitleaks $pinned is required and '$bin' is version '$found': $how"

root="$(git rev-parse --show-toplevel 2> /dev/null)" || fail "not inside a git repository"
# gitleaks loads a repository's .gitleaksignore whatever it is told: it would hide findings, so it is refused.
[ ! -e "$root/.gitleaksignore" ] || fail "$root/.gitleaksignore exists: it would hide findings, remove it"

work="$(mktemp -d)" || fail "cannot create a temporary folder"
trap 'rm -rf "$work"' EXIT
mkdir "$work/no-ignore-file"

# Runs gitleaks over one `git log` range. The scan sets its own `git log` options, so that no local setting changes what it sees:
# --no-color (color.ui or color.diff = always puts escape codes in the patch), --root (log.showRoot = false skips the root commit),
# --diff-merges=separate (a merge shows its diff against each parent, whatever log.diffMerges says), --text and --no-textconv (a
# `-diff` or `binary` attribute, or a textconv filter, would hide the lines of a file). Sets scan_status to 0 (clean), 1 (findings)
# or 2 (cannot run).
scan_range() {
  local range="$1" rc
  "$bin" git --no-banner --no-color -l warn --redact=100 -i "$work/no-ignore-file" --ignore-gitleaks-allow \
    --report-format template --report-template "$TOOL_DIR/report.tmpl" --report-path - \
    --config "$TOOL_DIR/gitleaks.toml" --exit-code 99 --log-opts="--no-color --root --diff-merges=separate --text --no-textconv $range" "$root" > "$work/report" 2> "$work/log"
  rc=$?
  # gitleaks exits 0 when git fails: its error lines tell.
  if grep -q ' ERR ' "$work/log"; then
    echo "gitleaks scan: gitleaks reported an error for '$range':" >&2
    grep ' ERR ' "$work/log" | sed 's/^/  /' >&2
    scan_status=2
  elif [ "$rc" -eq 99 ]; then
    echo "gitleaks scan: a secret is in the commits to scan; the value is not shown:" >&2
    grep -v '^$' "$work/report" | sed 's/^/  /' >&2
    scan_status=1
  elif [ "$rc" -eq 0 ]; then
    scan_status=0
  else
    echo "gitleaks scan: gitleaks cannot run (exit status $rc)" >&2
    scan_status=2
  fi
}

ranges=()
if [ "$mode" = --history ]; then
  # A shallow clone holds only the latest commits: a scan of it would pass without reading the rest.
  [ "$(git rev-parse --is-shallow-repository 2> /dev/null)" != true ] ||
    fail "a shallow clone cannot be scanned whole: fetch the full history with git fetch --unshallow"
  ranges=("HEAD")
else
  [[ "$remote" =~ $REMOTE_NAME ]] || fail "the remote name '$remote' is not a plain name"
  # Read and check every line before scanning: a bad line stops the push whatever the others hold. The `|| [ -n ... ]` reads
  # a last line that has no line break, which `read` reports as a failure.
  while read -r local_ref local_sha remote_ref remote_sha extra || [ -n "${local_ref:-}" ]; do
    [ -n "${local_ref:-}${local_sha:-}${remote_ref:-}${remote_sha:-}" ] || continue
    [ -n "$remote_sha" ] && [ -z "${extra:-}" ] || fail "a pre-push line needs four fields: '$local_ref $local_sha $remote_ref $remote_sha $extra'"
    for sha in "$local_sha" "$remote_sha"; do
      [[ "$sha" =~ $HEX40 || "$sha" =~ $HEX64 ]] || fail "'$sha' is not a commit hash"
    done
    # A deletion sends no commit.
    [[ "$local_sha" =~ $ZEROS ]] && continue
    # A tree or a blob can be pushed as a tag: the range below would be empty and the push would pass unread. An annotated tag
    # is peeled to its commit.
    git cat-file -e "$local_sha^{commit}" 2> /dev/null || fail "'$local_sha' is not a commit: push a branch or a tag of a commit"
    if ! git cat-file -e "$remote_sha^{commit}" 2> /dev/null; then
      # A new branch (an all-zero hash is no object) or a remote commit this clone does not have: everything not already on the remote.
      ranges+=("$local_sha --not --remotes=$remote")
    else
      ranges+=("$remote_sha..$local_sha")
    fi
  done
fi

status=0
# `${ranges[@]+...}` keeps an empty array from failing under `set -u` in bash 3.2.
for range in ${ranges[@]+"${ranges[@]}"}; do
  scan_range "$range"
  # A run that cannot scan outranks a finding; a finding outranks a clean scan.
  if [ "$scan_status" -eq 2 ]; then
    status=2
  elif [ "$scan_status" -eq 1 ] && [ "$status" -eq 0 ]; then
    status=1
  fi
done
exit "$status"
