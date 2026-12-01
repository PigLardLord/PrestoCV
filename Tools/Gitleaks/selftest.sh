#!/usr/bin/env bash
# The self-test of scan.sh, install.sh and the pre-push drop-in (ADR 0042). Each case runs in a throwaway repository under a
# temporary folder, with git's own variables and configuration out of the way, so that nothing touches the repository that
# runs it. The sample secret is built from pieces, so that no line of this repository is itself a secret.
# Usage: Tools/Gitleaks/selftest.sh   (PRESTOCV_GITLEAKS names the gitleaks to test with; otherwise the one on the PATH)
set -uo pipefail

TOOL_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$TOOL_DIR/../.." && pwd)"
SCAN="$TOOL_DIR/scan.sh"
INSTALL="$TOOL_DIR/install.sh"
HOOK="$ROOT/.githooks/pre-push.d/gitleaks"

# Run from a git hook, this would work on the hook's repository: clear git's variables first (the git-hook-gotchas of
# CONTRIBUTING). Split on purpose: git prints one name per line.
REPOSITORY_VARIABLES="$(git rev-parse --local-env-vars)"
# shellcheck disable=SC2086
unset $REPOSITORY_VARIABLES
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=selftest GIT_AUTHOR_EMAIL=selftest@example.invalid
export GIT_COMMITTER_NAME=selftest GIT_COMMITTER_EMAIL=selftest@example.invalid
for variable in $(env | sed -n 's/^\(GITLEAKS_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$variable"; done

REAL="$(command -v "${PRESTOCV_GITLEAKS:-gitleaks}")" || {
  echo "selftest: error: no gitleaks: run Tools/Gitleaks/install.sh <folder> and put it on the PATH, or set PRESTOCV_GITLEAKS" >&2
  exit 2
}
export PRESTOCV_GITLEAKS="$REAL"

tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT
# A temporary folder inside a repository would make "not a repository" a lie.
export GIT_CEILING_DIRECTORIES="$tmp"

failures=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; failures=$((failures + 1)); fi; }

# The sample secret, in pieces: an AWS access key id.
SECRET="AK""IA""ABCDEFGHIJKLMNOP"
ZERO="0000000000000000000000000000000000000000"

new_repo() { mkdir -p "$1" && git -C "$1" init -q && git -C "$1" checkout -q -b main; }
commit_file() { # <repo> <file> <line> <message>
  printf '%s\n' "$3" > "$1/$2" && git -C "$1" add -A && git -C "$1" commit -q -m "$4"
}
head_of() { git -C "$1" rev-parse HEAD; }
secret_line() { printf 'aws_key = %s\n' "$SECRET"; }

# Runs scan.sh in <dir> with <input> on its standard input; $ENVV holds extra NAME=value words for it.
# Sets rc and out (standard output and error together).
ENVV=""
run_scan() {
  local dir="$1" input="$2"
  shift 2
  # shellcheck disable=SC2086
  out="$(cd "$dir" && printf '%s\n' "$input" | env $ENVV "$SCAN" "$@" 2>&1)"
  rc=$?
}
leaks_nothing() { case "$out" in *"$SECRET"* | *ABCDEFGHIJKLMNOP*) return 1 ;; esac; }
push_line() { printf 'refs/heads/main %s refs/heads/main %s' "$1" "$2"; }

# A repository with a remote: c0 (clean) is on origin/main; c1 clean; c2 holds the secret.
base="$tmp/base"
new_repo "$base"
git init -q --bare "$tmp/remote.git" && git -C "$base" remote add origin "$tmp/remote.git"
commit_file "$base" readme.txt "hello" "clean"
c0="$(head_of "$base")"
git -C "$base" push -q origin main
commit_file "$base" notes.txt "more words" "clean again"
c1="$(head_of "$base")"
commit_file "$base" config.txt "$(secret_line)" "adds a key"
c2="$(head_of "$base")"

# --- Pushes
run_scan "$base" "$(push_line "$c1" "$c0")" --push origin
check "a push with no secret goes through" '[ "$rc" -eq 0 ] && [ -z "$out" ]'

run_scan "$base" "$(push_line "$c2" "$c0")" --push origin
check "a push with a secret is refused" '[ "$rc" -eq 1 ]'
check "  and names the file, the line, the kind of secret and the commit" 'grep -q "config.txt:1 aws-access-token $c2" <<< "$out"'
check "  and never shows the value" 'leaks_nothing'

run_scan "$base" "$(push_line "$c2" "$c1")" --push origin
check "only the commits of the push count: the secret is in the last one" '[ "$rc" -eq 1 ]'

# A secret already on the remote, then a clean commit: the push sends only the clean one.
old="$tmp/old"
new_repo "$old"
git init -q --bare "$tmp/old-remote.git" && git -C "$old" remote add origin "$tmp/old-remote.git"
commit_file "$old" config.txt "$(secret_line)" "adds a key"
o0="$(head_of "$old")"
git -C "$old" push -q origin main
commit_file "$old" readme.txt "hello" "clean"
o1="$(head_of "$old")"
run_scan "$old" "$(push_line "$o1" "$o0")" --push origin
check "a secret already on the remote is not scanned again" '[ "$rc" -eq 0 ]'

git -C "$old" checkout -q -b feature
commit_file "$old" other.txt "words" "clean on a new branch"
run_scan "$old" "refs/heads/feature $(head_of "$old") refs/heads/feature $ZERO" --push origin
check "a new branch scans only what the remote lacks" '[ "$rc" -eq 0 ]'
commit_file "$old" third.txt "$(secret_line)" "adds a key on a new branch"
run_scan "$old" "refs/heads/feature $(head_of "$old") refs/heads/feature $ZERO" --push origin
check "a new branch with a secret is refused" '[ "$rc" -eq 1 ] && grep -q "third.txt:1 aws-access-token" <<< "$out"'

run_scan "$base" "(delete) $ZERO refs/heads/gone $c2" --push origin
check "a deletion sends no commit" '[ "$rc" -eq 0 ] && [ -z "$out" ]'

other="1234567890abcdef1234567890abcdef12345678"
run_scan "$base" "$(push_line "$c2" "$other")" --push origin
check "a remote commit this clone lacks: what the remote does not have is scanned" '[ "$rc" -eq 1 ]'

run_scan "$base" "$(push_line "$c1" "$c0")
$(push_line "$c2" "$c0")" --push origin
check "every line of a push counts" '[ "$rc" -eq 1 ]'

run_scan "$base" "" --push origin
check "a push of nothing goes through" '[ "$rc" -eq 0 ]'

# --- Lines and arguments that are not what they should be
run_scan "$base" "$(push_line zzz "$c0")" --push origin
check "a hash that is not hexadecimal stops the push" '[ "$rc" -eq 2 ] && grep -q "is not a commit hash" <<< "$out"'
run_scan "$base" "$(push_line "$c2" HEAD)" --push origin
check "a name in place of a hash stops the push" '[ "$rc" -eq 2 ] && grep -q "is not a commit hash" <<< "$out"'
run_scan "$base" "$(push_line "${c2%?}" "$c0")" --push origin
check "a hash of 39 characters stops the push" '[ "$rc" -eq 2 ]'
run_scan "$base" "refs/heads/main $c2" --push origin
check "a line with fewer than four fields stops the push" '[ "$rc" -eq 2 ] && grep -q "four fields" <<< "$out"'
run_scan "$base" "$(push_line "$c2" "$c0") extra" --push origin
check "a line with more than four fields stops the push" '[ "$rc" -eq 2 ] && grep -q "four fields" <<< "$out"'
run_scan "$base" "$(push_line "$c1" "$c0")" --push 'origin;touch x'
check "a remote name with shell characters stops the push" '[ "$rc" -eq 2 ] && grep -q "not a plain name" <<< "$out"'
run_scan "$base" "$(push_line "$c1" "$c0")" --push 'a
b'
check "a remote name with a line break stops the push" '[ "$rc" -eq 2 ] && grep -q "not a plain name" <<< "$out"'
run_scan "$base" "" --push
check "--push without a remote is refused" '[ "$rc" -eq 2 ] && grep -q "usage" <<< "$out"'
run_scan "$base" "" --nothing
check "an unknown argument is refused" '[ "$rc" -eq 2 ] && grep -q "usage" <<< "$out"'
run_scan "$base" ""
check "no argument is refused" '[ "$rc" -eq 2 ] && grep -q "usage" <<< "$out"'

# --- The whole history
gone="$tmp/gone"
new_repo "$gone"
commit_file "$gone" config.txt "$(secret_line)" "adds a key"
commit_file "$gone" config.txt "nothing here" "removes it"
run_scan "$gone" "" --history
check "--history finds a secret that only the history holds" '[ "$rc" -eq 1 ] && grep -q "config.txt:1 aws-access-token" <<< "$out"'
check "  and never shows the value" 'leaks_nothing'
clean="$tmp/clean"
new_repo "$clean"
commit_file "$clean" readme.txt "hello" "clean"
run_scan "$clean" "" --history
check "--history of a clean repository passes" '[ "$rc" -eq 0 ] && [ -z "$out" ]'

# --- What must not weaken the rules
rules="$tmp/rules"
new_repo "$rules"
commit_file "$rules" config.txt "$(secret_line)" "adds a key"
r0="$(head_of "$rules")"
printf 'title = "no rules"\n' > "$tmp/no-rules.toml"

ENVV="GITLEAKS_CONFIG=$tmp/no-rules.toml GITLEAKS_CONFIG_TOML=title=x"
run_scan "$rules" "" --history
check "GITLEAKS_CONFIG and GITLEAKS_CONFIG_TOML do not replace the rules" '[ "$rc" -eq 1 ]'
ENVV=""

printf '[allowlist]\npaths = ["config.txt"]\n' > "$rules/.gitleaks.toml"
run_scan "$rules" "" --history
check "a repository .gitleaks.toml does not replace the rules" '[ "$rc" -eq 1 ]'
rm "$rules/.gitleaks.toml"

printf '%s:config.txt:aws-access-token:1\n' "$r0" > "$rules/.gitleaksignore"
run_scan "$rules" "" --history
check "a repository .gitleaksignore is refused" '[ "$rc" -eq 2 ] && grep -q "gitleaksignore" <<< "$out"'
rm "$rules/.gitleaksignore"

mkdir "$rules/sub"
printf '%s:config.txt:aws-access-token:1\n' "$r0" > "$rules/sub/.gitleaksignore"
run_scan "$rules/sub" "" --history
check "a .gitleaksignore in the folder the scan runs from hides nothing" '[ "$rc" -eq 1 ]'
rm -r "$rules/sub"

commit_file "$rules" allowed.txt "$(secret_line) # gitleaks:allow" "allows it inline"
run_scan "$rules" "" --history
check "a gitleaks:allow comment does not hide a finding" '[ "$rc" -eq 1 ] && grep -q "allowed.txt:1 aws-access-token" <<< "$out"'

# --- When the scan cannot run
mkdir "$tmp/not-a-repository"
run_scan "$tmp/not-a-repository" "" --history
check "outside a repository the scan cannot run" '[ "$rc" -eq 2 ] && grep -q "not inside a git repository" <<< "$out"'

ENVV="PRESTOCV_GITLEAKS=$tmp/no-such-gitleaks"
run_scan "$clean" "" --history
check "a missing gitleaks cannot run, and says how to install it" '[ "$rc" -eq 2 ] && grep -q "is not installed" <<< "$out" && grep -q "install.sh" <<< "$out"'

# A stand-in for gitleaks: it logs its arguments and the GITLEAKS_ variables it was given, and misbehaves on request.
fake="$tmp/fake-gitleaks"
cat > "$fake" <<'FAKE'
#!/bin/sh
if [ "$1" = version ]; then echo "${FAKE_VERSION:-8.30.1}"; exit 0; fi
printf '%s\n' "$*" >> "$FAKE_LOG"
env | grep '^GITLEAKS_' >> "$FAKE_LOG.env"
case "${FAKE_MODE:-ok}" in
  error) echo "12:00AM ERR something broke" >&2; exit 0 ;;
  crash) exit 1 ;;
esac
exit 0
FAKE
chmod +x "$fake"
fake_env() { ENVV="PRESTOCV_GITLEAKS=$fake FAKE_LOG=$tmp/fake.log $*"; : > "$tmp/fake.log"; : > "$tmp/fake.log.env"; }

fake_env FAKE_VERSION=8.0.0
run_scan "$clean" "" --history
check "another gitleaks version cannot run" '[ "$rc" -eq 2 ] && grep -q "8.30.1 is required" <<< "$out"'
fake_env FAKE_VERSION=v8.30.1
run_scan "$clean" "" --history
check "the pinned version is accepted with or without a leading v" '[ "$rc" -eq 0 ]'

fake_env FAKE_MODE=error
run_scan "$clean" "" --history
check "an error line of gitleaks cannot pass as a clean scan" '[ "$rc" -eq 2 ] && grep -q "something broke" <<< "$out"'
fake_env FAKE_MODE=crash
run_scan "$clean" "" --history
check "an exit status other than clean or findings cannot run" '[ "$rc" -eq 2 ] && grep -q "cannot run" <<< "$out"'

fake_env FAKE_MODE=ok GITLEAKS_CONFIG=/x GITLEAKS_CONFIG_TOML=title=x
run_scan "$clean" "" --history
log="$(cat "$tmp/fake.log")"
check "gitleaks is started with the pinned rules, no ignore file, no allow comments, a redacted log and the whole history" \
  '[ "$rc" -eq 0 ] && grep -q -e "--redact=100" <<< "$log" && grep -q -e "--ignore-gitleaks-allow" <<< "$log" &&
   grep -q -e "--config $TOOL_DIR/gitleaks.toml" <<< "$log" && grep -q -e "--report-template $TOOL_DIR/report.tmpl" <<< "$log" &&
   grep -q -e "--exit-code 99" <<< "$log" && grep -q -e " -i /" <<< "$log" && grep -q -e "--log-opts=HEAD" <<< "$log"'
check "gitleaks is started without GITLEAKS_ variables" '[ ! -s "$tmp/fake.log.env" ]'
ENVV=""

# --- The pre-push drop-in
hookrepo="$tmp/hookrepo"
new_repo "$hookrepo"
run_hook() { out="$(cd "$hookrepo" && printf '%s\n' "$1" | "$HOOK" upstream https://example.invalid/x.git 2>&1)"; rc=$?; }
run_hook "line"
check "the drop-in skips on a branch without the scan" '[ "$rc" -eq 0 ] && grep -q "skipped" <<< "$out"'
mkdir -p "$hookrepo/Tools/Gitleaks"
printf '#!/bin/sh\necho "args: $*"; cat\n' > "$hookrepo/Tools/Gitleaks/scan.sh"
run_hook "line"
check "the drop-in fails when the scan exists but is not executable" '[ "$rc" -eq 1 ] && grep -q "did NOT run" <<< "$out"'
chmod +x "$hookrepo/Tools/Gitleaks/scan.sh"
run_hook "refs/heads/a x refs/heads/a y"
check "the drop-in gives the scan the remote name and the push lines" \
  '[ "$rc" -eq 0 ] && grep -q "^args: --push upstream$" <<< "$out" && grep -q "^refs/heads/a x refs/heads/a y$" <<< "$out"'

# --- install.sh, against a folder of tarballs on disk
dl="$tmp/download/v9.9.9"
mkdir -p "$dl" "$tmp/pack"
printf '#!/bin/sh\necho 9.9.9\n' > "$tmp/pack/gitleaks"
chmod +x "$tmp/pack/gitleaks"
printf 'version 9.9.9\n' > "$tmp/good.pins"
printf 'version 9.9.9\n' > "$tmp/bad.pins"
for build in darwin_arm64 darwin_x64 linux_arm64 linux_x64; do
  tar -czf "$dl/gitleaks_9.9.9_$build.tar.gz" -C "$tmp/pack" gitleaks
  if command -v sha256sum > /dev/null 2>&1; then sum="$(sha256sum "$dl/gitleaks_9.9.9_$build.tar.gz" | awk '{ print $1 }')"
  else sum="$(shasum -a 256 "$dl/gitleaks_9.9.9_$build.tar.gz" | awk '{ print $1 }')"; fi
  printf 'sha256 %s %s\n' "$build" "$sum" >> "$tmp/good.pins"
  printf 'sha256 %s %s\n' "$build" "0000000000000000000000000000000000000000000000000000000000000000" >> "$tmp/bad.pins"
done
install_out="$(PRESTOCV_GITLEAKS_PINS="$tmp/good.pins" PRESTOCV_GITLEAKS_BASE_URL="file://$tmp/download" "$INSTALL" "$tmp/bin-good" 2>&1)"
install_rc=$?
check "install.sh installs a tarball whose checksum is the pinned one" '[ "$install_rc" -eq 0 ] && [ -x "$tmp/bin-good/gitleaks" ]'
install_out="$(PRESTOCV_GITLEAKS_PINS="$tmp/bad.pins" PRESTOCV_GITLEAKS_BASE_URL="file://$tmp/download" "$INSTALL" "$tmp/bin-bad" 2>&1)"
install_rc=$?
check "install.sh refuses a tarball whose checksum is not the pinned one, and installs nothing" \
  '[ "$install_rc" -eq 1 ] && grep -q "not installed" <<< "$install_out" && [ ! -e "$tmp/bin-bad/gitleaks" ]'
install_out="$(PRESTOCV_GITLEAKS_PINS="$tmp/good.pins" PRESTOCV_GITLEAKS_BASE_URL="file://$tmp/nothing-here" "$INSTALL" "$tmp/bin-none" 2>&1)"
install_rc=$?
check "install.sh fails when it cannot download" '[ "$install_rc" -eq 1 ] && grep -q "cannot download" <<< "$install_out" && [ ! -e "$tmp/bin-none/gitleaks" ]'
install_out="$("$INSTALL" 2>&1)"
install_rc=$?
check "install.sh needs a folder" '[ "$install_rc" -eq 2 ]'

echo "selftest: $failures failed"
exit $((failures > 0))
