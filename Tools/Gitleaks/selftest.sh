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
# Git compares real paths (on a Mac the temporary folder is behind a symlink), so resolve it. A repository above the temporary
# folder must not turn "not a repository" into a lie: git stops looking for one at this ceiling.
tmp="$(cd "$tmp" && pwd -P)" || exit 2
export GIT_CEILING_DIRECTORIES="$tmp"

failures=0
contains() { grep -qF -e "$2" <<< "$1"; } # <text> <fixed string>
# One condition, written as a word, so that no case needs eval: rc=<n> (scan's exit status), irc=<n> (install's),
# out~<text> / out!~<text> (the output holds / lacks it), out= (empty), outline~<line> (a whole line), iout~<text>,
# log~<text> (the fake gitleaks' log), nosecret, fakeenv-empty, exec:<path>, absent:<path>.
condition_holds() {
  case "$1" in
    rc=*) [ "$rc" = "${1#rc=}" ] ;;
    irc=*) [ "$install_rc" = "${1#irc=}" ] ;;
    out~*) contains "$out" "${1#out~}" ;;
    out!~*) ! contains "$out" "${1#out!~}" ;;
    out=) [ -z "$out" ] ;;
    outline~*) grep -qxF -e "${1#outline~}" <<< "$out" ;;
    iout~*) contains "$install_out" "${1#iout~}" ;;
    log~*) contains "$log" "${1#log~}" ;;
    nosecret) leaks_nothing ;;
    remote-lacks:*) ! git -C "$tmp/pushed-remote.git" rev-parse --verify -q "${1#remote-lacks:}" > /dev/null ;;
    remote-at:*) [ "$(remote_head)" = "${1#remote-at:}" ] ;;
    target-untouched) [ "$(cat "$tmp/link-target")" = untouched ] ;;
    fakeenv-empty) [ ! -s "$tmp/fake.log.env" ] ;;
    exec:*) [ -x "${1#exec:}" ] ;;
    absent:*) [ ! -e "${1#absent:}" ] ;;
    *) echo "selftest: unknown condition '$1'" >&2; return 1 ;;
  esac
}
# check "<what holds>" <condition>...: passes when every condition holds.
check() {
  local name="$1" condition ok=1
  shift
  for condition in "$@"; do condition_holds "$condition" || { ok=0; break; }; done
  if [ "$ok" -eq 1 ]; then echo "ok   $name"; else echo "FAIL $name"; failures=$((failures + 1)); fi
}

# The sample secret, in pieces: an AWS access key id.
SECRET="AK""IA""ABCDEFGHIJKLMNOP"
ZERO="0000000000000000000000000000000000000000"

new_repo() { mkdir -p "$1" && git -C "$1" init -q && git -C "$1" checkout -q -b main; }
commit_file() { # <repo> <file> <line> <message>
  printf '%s\n' "$3" > "$1/$2" && git -C "$1" add -A && git -C "$1" commit -q -m "$4"
}
head_of() { git -C "$1" rev-parse HEAD; }
secret_line() { printf 'aws_key = %s\n' "$SECRET"; }

# Runs scan.sh in <dir> with <input> and $EOL on its standard input; the array ENVV holds extra NAME=value words for it.
# Sets rc and out (standard output and error together).
ENVV=()
EOL='\n'
run_scan() {
  local dir="$1" input="$2"
  shift 2
  out="$(cd "$dir" && printf '%s%b' "$input" "$EOL" | env ${ENVV[@]+"${ENVV[@]}"} "$SCAN" "$@" 2>&1)"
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
check "a push with no secret goes through" rc=0 out=

run_scan "$base" "$(push_line "$c2" "$c0")" --push origin
check "a push with a secret is refused" rc=1
check "  and names the file, the line, the kind of secret and the commit" "out~config.txt:1 aws-access-token $c2"
check "  and never shows the value" nosecret

run_scan "$base" "$(push_line "$c2" "$c1")" --push origin
check "only the commits of the push count: the secret is in the last one" rc=1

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
check "a secret already on the remote is not scanned again" rc=0

git -C "$old" checkout -q -b feature
commit_file "$old" other.txt "words" "clean on a new branch"
run_scan "$old" "refs/heads/feature $(head_of "$old") refs/heads/feature $ZERO" --push origin
check "a new branch scans only what the remote lacks" rc=0
commit_file "$old" third.txt "$(secret_line)" "adds a key on a new branch"
run_scan "$old" "refs/heads/feature $(head_of "$old") refs/heads/feature $ZERO" --push origin
check "a new branch with a secret is refused" rc=1 "out~third.txt:1 aws-access-token"

run_scan "$base" "(delete) $ZERO refs/heads/gone $c2" --push origin
check "a deletion sends no commit" rc=0 out=

other="1234567890abcdef1234567890abcdef12345678"
run_scan "$base" "$(push_line "$c2" "$other")" --push origin
check "a remote commit this clone lacks: what the remote does not have is scanned" rc=1

run_scan "$base" "$(push_line "$c1" "$c0")
$(push_line "$c2" "$c0")" --push origin
check "every line of a push counts" rc=1
run_scan "$base" "$(push_line "$c2" "$c0")
$(push_line "$c1" "$c0")" --push origin
check "every line of a push counts, whichever comes first" rc=1

run_scan "$base" "" --push origin
check "a push of nothing goes through" rc=0

# The last line of the input may lack its line break: it must still be read.
EOL=''
run_scan "$base" "$(push_line "$c2" "$c0")" --push origin
check "a last line without a line break is scanned and refused" rc=1 "out~config.txt:1 aws-access-token $c2"
run_scan "$base" "$(push_line "$c1" "$c0")" --push origin
check "a clean last line without a line break goes through" rc=0 out=
EOL='\n'

# A secret that only a merge commit adds (an evil merge, or the resolution of a conflict): git log shows no diff for a merge
# unless told to, so it is read with --diff-merges=separate.
mrg="$tmp/mrg"
new_repo "$mrg"
git init -q --bare "$tmp/mrg-remote.git" && git -C "$mrg" remote add origin "$tmp/mrg-remote.git"
commit_file "$mrg" readme.txt "hello" "clean"
m0="$(head_of "$mrg")"
git -C "$mrg" push -q origin main
git -C "$mrg" checkout -q -b side
commit_file "$mrg" side.txt "side words" "clean on a side branch"
git -C "$mrg" checkout -q main
commit_file "$mrg" main.txt "main words" "clean on main"
git -C "$mrg" merge -q --no-ff --no-commit side > /dev/null 2>&1
secret_line > "$mrg/merged.txt" && git -C "$mrg" add merged.txt && git -C "$mrg" commit -q -m "merges and adds a key"
m1="$(head_of "$mrg")"
run_scan "$mrg" "" --history
check "--history finds a secret that only a merge commit adds" rc=1 "out~merged.txt:1 aws-access-token $m1" nosecret
run_scan "$mrg" "$(push_line "$m1" "$m0")" --push origin
check "a push finds a secret that only a merge commit adds" rc=1 "out~merged.txt:1 aws-access-token $m1" nosecret
run_scan "$mrg" "refs/heads/main $m1 refs/heads/main $ZERO" --push origin
check "a new branch finds a secret that only a merge commit adds" rc=1 "out~merged.txt:1 aws-access-token $m1" nosecret

cnf="$tmp/cnf"
new_repo "$cnf"
commit_file "$cnf" shared.txt "start" "clean"
git -C "$cnf" checkout -q -b side
commit_file "$cnf" shared.txt "side" "changes the line on the side"
git -C "$cnf" checkout -q main
commit_file "$cnf" shared.txt "main" "changes the line on main"
git -C "$cnf" merge --no-edit side > /dev/null 2>&1
secret_line > "$cnf/shared.txt" && git -C "$cnf" add shared.txt && git -C "$cnf" commit -q --no-edit
run_scan "$cnf" "" --history
check "--history finds a secret that only the resolution of a conflict holds" rc=1 "out~shared.txt:1 aws-access-token $(head_of "$cnf")" nosecret

# --- Messages: a secret in a commit message or an annotated tag's message is read too
msg="$tmp/msg"
new_repo "$msg"
git init -q --bare "$tmp/msg-remote.git" && git -C "$msg" remote add origin "$tmp/msg-remote.git"
commit_file "$msg" readme.txt "hello" "clean"
g0="$(head_of "$msg")"
git -C "$msg" push -q origin main
commit_file "$msg" notes.txt "more words" "a clean message"
g1="$(head_of "$msg")"
commit_file "$msg" more.txt "other words" "adds words, token $SECRET in the message"
g2="$(head_of "$msg")"
run_scan "$msg" "$(push_line "$g1" "$g0")" --push origin
check "a push whose messages are clean goes through" rc=0 out=
run_scan "$msg" "$(push_line "$g2" "$g0")" --push origin
check "a push whose commit message holds a secret is refused" rc=1
check "  and names the commit and the kind of secret" "out~$g2" "out~aws-access-token"
check "  and never shows the value" nosecret
run_scan "$msg" "refs/heads/main $g2 refs/heads/main $ZERO" --push origin
check "a new branch whose commit message holds a secret is refused" rc=1 "out~$g2" "out~aws-access-token" nosecret
run_scan "$msg" "" --history
check "--history finds a secret in a commit message" rc=1 "out~$g2" "out~aws-access-token" nosecret
# A multi-line message: the secret is on a later line.
git -C "$msg" commit -q --allow-empty -m "subject" -m "body line one" -m "key: $SECRET"
g3="$(head_of "$msg")"
run_scan "$msg" "$(push_line "$g3" "$g2")" --push origin
check "a secret in the body of a message is found" rc=1 "out~$g3" nosecret
# Only the commits of the push count: the secret message is already behind the remote ref.
git -C "$msg" update-ref refs/remotes/origin/main "$g3"
git -C "$msg" commit -q --allow-empty -m "clean after"
g4="$(head_of "$msg")"
run_scan "$msg" "$(push_line "$g4" "$g3")" --push origin
check "a message already on the remote is not scanned again" rc=0 out=
git -C "$msg" tag light "$g4"
run_scan "$msg" "refs/tags/light $g4 refs/tags/light $ZERO" --push origin
check "a lightweight tag has no message and goes through" rc=0 out=

tg="$tmp/tg"
new_repo "$tg"
git init -q --bare "$tmp/tg-remote.git" && git -C "$tg" remote add origin "$tmp/tg-remote.git"
commit_file "$tg" readme.txt "hello" "clean"
git -C "$tg" push -q origin main
git -C "$tg" tag -a v1 -m "a clean release note"
t1="$(git -C "$tg" rev-parse v1)"
run_scan "$tg" "refs/tags/v1 $t1 refs/tags/v1 $ZERO" --push origin
check "an annotated tag with a clean message goes through" rc=0 out=
git -C "$tg" tag -a v2 -m "release" -m "key $SECRET"
t2="$(git -C "$tg" rev-parse v2)"
run_scan "$tg" "refs/tags/v2 $t2 refs/tags/v2 $ZERO" --push origin
check "an annotated tag whose message holds a secret is refused" rc=1 "out~$t2" "out~aws-access-token" nosecret
run_scan "$tg" "refs/tags/v2 $ZERO refs/tags/v2 $t2" --push origin
check "deleting a tag sends nothing" rc=0 out=
run_scan "$tg" "" --history
check "--history finds a secret in a tag message" rc=1 "out~$t2" "out~aws-access-token" nosecret

# A message that cannot be written whole (a full disk) must stop the scan, not pass it unread. A sed on the PATH that fails on the
# scan's header cut, after writing nothing, stands in for the full disk; every other sed call goes to the real one.
REAL_SED="$(command -v sed)"
mkdir "$tmp/failing-sed"
cat > "$tmp/failing-sed/sed" <<FAILING
#!/usr/bin/env bash
[ "\$1" = '1,/^\$/d' ] && exit 4
exec "$REAL_SED" "\$@"
FAILING
chmod +x "$tmp/failing-sed/sed"
ENVV=("PATH=$tmp/failing-sed:$PATH")
run_scan "$msg" "$(push_line "$g2" "$g0")" --push origin
check "a commit message that cannot be written stops the scan" rc=2 nosecret
run_scan "$tg" "refs/tags/v2 $t2 refs/tags/v2 $ZERO" --push origin
check "a tag message that cannot be written stops the scan" rc=2 nosecret
ENVV=()

# The messages are scanned from another folder: a gitleaks named by a relative path, or found through a relative PATH entry, and
# a relative temporary folder must still be found there. run_scan runs in $msg, so ../relative-bin is $tmp/relative-bin.
mkdir "$tmp/relative-bin" "$msg/relative-tmp" && ln -s "$REAL" "$tmp/relative-bin/gitleaks"
ENVV=("PRESTOCV_GITLEAKS=../relative-bin/gitleaks")
run_scan "$msg" "$(push_line "$g1" "$g0")" --push origin
check "a gitleaks named by a relative path scans the messages: a clean push goes through" rc=0 out=
run_scan "$msg" "$(push_line "$g2" "$g0")" --push origin
check "  and a secret in a message is refused" rc=1 "out~$g2" nosecret
ENVV=(-u PRESTOCV_GITLEAKS "PATH=../relative-bin:$PATH")
run_scan "$msg" "$(push_line "$g2" "$g0")" --push origin
check "a gitleaks found through a relative PATH entry scans the messages" rc=1 "out~$g2" nosecret
ENVV=("TMPDIR=relative-tmp")
run_scan "$msg" "$(push_line "$g2" "$g0")" --push origin
check "a relative temporary folder still scans the messages" rc=1 "out~$g2" nosecret
ENVV=()

# --- Local git settings must not change what the scan sees: it sets its own git log options
# A repository whose root commit holds the secret, and a clean commit after it.
set_up="$tmp/settings"
new_repo "$set_up"
commit_file "$set_up" config.txt "$(secret_line)" "adds a key"
commit_file "$set_up" readme.txt "hello" "clean"
settings_head="$(head_of "$set_up")"
root_commit="$(git -C "$set_up" rev-list --max-parents=0 HEAD)"
settings_hit() { echo "out~config.txt:1 aws-access-token $root_commit"; }

for key in color.ui color.diff; do
  git -C "$set_up" config "$key" always
  run_scan "$set_up" "" --history
  check "$key=always does not blind the scan" rc=1 "$(settings_hit)" nosecret
  git -C "$set_up" config --unset "$key"
done
ENVV=(GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=color.diff GIT_CONFIG_VALUE_0=always)
run_scan "$set_up" "" --history
check "color.diff=always given through GIT_CONFIG_COUNT (git -c) does not blind the scan" rc=1 "$(settings_hit)" nosecret
ENVV=()

git -C "$set_up" config log.showRoot false
run_scan "$set_up" "" --history
check "log.showRoot=false does not hide the root commit from --history" rc=1 "$(settings_hit)" nosecret
run_scan "$set_up" "refs/heads/main $settings_head refs/heads/main $ZERO" --push origin
check "log.showRoot=false does not hide the root commit from the push of a new branch" rc=1 "$(settings_hit)" nosecret
git -C "$set_up" config --unset log.showRoot

for mode in cc combined off; do
  git -C "$mrg" config log.diffMerges "$mode"
  run_scan "$mrg" "" --history
  check "log.diffMerges=$mode does not hide what a merge commit adds" rc=1 "out~merged.txt:1 aws-access-token $m1" nosecret
done
git -C "$mrg" config --unset log.diffMerges

attr="$tmp/attr"
new_repo "$attr"
printf '* -diff\n' > "$attr/.gitattributes"
commit_file "$attr" config.txt "$(secret_line)" "adds a key under a -diff attribute"
run_scan "$attr" "" --history
check "a '* -diff' line in .gitattributes does not hide a file" rc=1 "out~config.txt:1 aws-access-token" nosecret
infoattr="$tmp/infoattr"
new_repo "$infoattr"
mkdir -p "$infoattr/.git/info"
printf '*.pbxproj binary\n' > "$infoattr/.git/info/attributes"
commit_file "$infoattr" project.pbxproj "$(secret_line)" "adds a key to a project file"
run_scan "$infoattr" "" --history
check "a '*.pbxproj binary' line in .git/info/attributes does not hide a file" rc=1 "out~project.pbxproj:1 aws-access-token" nosecret
conv="$tmp/conv"
new_repo "$conv"
printf '*.txt diff=hide\n' > "$conv/.gitattributes"
git -C "$conv" config diff.hide.textconv 'echo nothing-to-see #'
commit_file "$conv" config.txt "$(secret_line)" "adds a key behind a textconv filter"
run_scan "$conv" "" --history
check "a textconv filter does not hide a file" rc=1 "out~config.txt:1 aws-access-token" nosecret

# --- A shallow clone cannot be scanned whole
git clone -q --depth 1 "file://$set_up" "$tmp/shallow" 2> /dev/null
run_scan "$tmp/shallow" "" --history
check "--history refuses a shallow clone" rc=2 "out~shallow clone" "out~git fetch --unshallow"

# --- Objects that are not commits, and tags of commits
tree_sha="$(git -C "$base" rev-parse "$c2^{tree}")"
run_scan "$base" "refs/tags/x $tree_sha refs/tags/x $ZERO" --push origin
check "a push of a tree is refused: it is no commit" rc=2 "out~is not a commit"
git -C "$base" tag -a clean-tag -m "clean" "$c1"
git -C "$base" tag -a secret-tag -m "secret" "$c2"
run_scan "$base" "refs/tags/clean-tag $(git -C "$base" rev-parse clean-tag) refs/tags/clean-tag $ZERO" --push origin
check "an annotated tag of a clean commit goes through" rc=0 out=
run_scan "$base" "refs/tags/secret-tag $(git -C "$base" rev-parse secret-tag) refs/tags/secret-tag $ZERO" --push origin
check "an annotated tag of a commit with a secret is refused" rc=1 "out~config.txt:1 aws-access-token $c2" nosecret

# --- Lines and arguments that are not what they should be
run_scan "$base" "$(push_line zzz "$c0")" --push origin
check "a hash that is not hexadecimal stops the push" rc=2 "out~is not a commit hash"
run_scan "$base" "$(push_line "$c2" HEAD)" --push origin
check "a name in place of a hash stops the push" rc=2 "out~is not a commit hash"
run_scan "$base" "$(push_line "${c2%?}" "$c0")" --push origin
check "a hash of 39 characters stops the push" rc=2
run_scan "$base" "refs/heads/main $c2" --push origin
check "a line with fewer than four fields stops the push" rc=2 "out~four fields"
run_scan "$base" "$(push_line "$c2" "$c0") extra" --push origin
check "a line with more than four fields stops the push" rc=2 "out~four fields"
run_scan "$base" "$(push_line "$c1" "$c0")" --push 'origin;touch x'
check "a remote name with shell characters stops the push" rc=2 "out~not a plain name"
run_scan "$base" "$(push_line "$c1" "$c0")" --push 'a
b'
check "a remote name with a line break stops the push" rc=2 "out~not a plain name"
run_scan "$base" "" --push
check "--push without a remote is refused" rc=2 "out~usage"
run_scan "$base" "" --nothing
check "an unknown argument is refused" rc=2 "out~usage"
run_scan "$base" ""
check "no argument is refused" rc=2 "out~usage"

# --- The whole history
gone="$tmp/gone"
new_repo "$gone"
commit_file "$gone" config.txt "$(secret_line)" "adds a key"
commit_file "$gone" config.txt "nothing here" "removes it"
run_scan "$gone" "" --history
check "--history finds a secret that only the history holds" rc=1 "out~config.txt:1 aws-access-token"
check "  and never shows the value" nosecret
clean="$tmp/clean"
new_repo "$clean"
commit_file "$clean" readme.txt "hello" "clean"
run_scan "$clean" "" --history
check "--history of a clean repository passes" rc=0 out=

# --- What must not weaken the rules
rules="$tmp/rules"
new_repo "$rules"
commit_file "$rules" config.txt "$(secret_line)" "adds a key"
r0="$(head_of "$rules")"
printf 'title = "no rules"\n' > "$tmp/no-rules.toml"

ENVV=("GITLEAKS_CONFIG=$tmp/no-rules.toml")
run_scan "$rules" "" --history
check "GITLEAKS_CONFIG does not replace the rules" rc=1
ENVV=("GITLEAKS_CONFIG_TOML=title=x")
run_scan "$rules" "" --history
check "GITLEAKS_CONFIG_TOML does not replace the rules" rc=1
ENVV=()

printf '[allowlist]\npaths = ["config.txt"]\n' > "$rules/.gitleaks.toml"
run_scan "$rules" "" --history
check "a repository .gitleaks.toml does not replace the rules" rc=1
rm "$rules/.gitleaks.toml"

printf '%s:config.txt:aws-access-token:1\n' "$r0" > "$rules/.gitleaksignore"
run_scan "$rules" "" --history
check "a repository .gitleaksignore is refused" rc=2 "out~gitleaksignore"
rm "$rules/.gitleaksignore"

mkdir "$rules/sub"
printf '%s:config.txt:aws-access-token:1\n' "$r0" > "$rules/sub/.gitleaksignore"
run_scan "$rules/sub" "" --history
check "a .gitleaksignore in the folder the scan runs from hides nothing" rc=1
rm -r "$rules/sub"

commit_file "$rules" allowed.txt "$(secret_line) # gitleaks:allow" "allows it inline"
run_scan "$rules" "" --history
check "a gitleaks:allow comment does not hide a finding" rc=1 "out~allowed.txt:1 aws-access-token"

# --- When the scan cannot run
mkdir "$tmp/not-a-repository"
run_scan "$tmp/not-a-repository" "" --history
check "outside a repository the scan cannot run" rc=2 "out~not inside a git repository"

ENVV=("PRESTOCV_GITLEAKS=$tmp/no-such-gitleaks")
run_scan "$clean" "" --history
check "a missing gitleaks cannot run, and says how to install it" rc=2 "out~is not installed" "out~install.sh"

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
fake_env() { ENVV=("PRESTOCV_GITLEAKS=$fake" "FAKE_LOG=$tmp/fake.log" "$@"); : > "$tmp/fake.log"; : > "$tmp/fake.log.env"; }

fake_env FAKE_VERSION=8.0.0
run_scan "$clean" "" --history
check "another gitleaks version cannot run" rc=2 "out~8.30.1 is required"
fake_env FAKE_VERSION=v8.30.1
run_scan "$clean" "" --history
check "the pinned version is accepted with or without a leading v" rc=0

fake_env FAKE_MODE=error
run_scan "$clean" "" --history
check "an error line of gitleaks cannot pass as a clean scan" rc=2 "out~something broke"
fake_env FAKE_MODE=crash
run_scan "$clean" "" --history
check "an exit status other than clean or findings cannot run" rc=2 "out~cannot run"

fake_env FAKE_MODE=ok
run_scan "$clean" "" --history
log="$(cat "$tmp/fake.log")"
check "gitleaks is started with the pinned rules, no ignore file, no allow comments, a redacted log and the whole history, merges included" \
  rc=0 "log~--redact=100" "log~--ignore-gitleaks-allow" "log~--config $TOOL_DIR/gitleaks.toml" \
  "log~--report-template $TOOL_DIR/report.tmpl" "log~--exit-code 99" "log~ -i /" "log~--log-opts=--no-color --root --diff-merges=separate --text --no-textconv HEAD"
fake_env FAKE_MODE=ok GITLEAKS_CONFIG=/x
run_scan "$clean" "" --history
check "gitleaks is started without GITLEAKS_CONFIG" rc=0 fakeenv-empty
fake_env FAKE_MODE=ok GITLEAKS_CONFIG_TOML=title=x
run_scan "$clean" "" --history
check "gitleaks is started without GITLEAKS_CONFIG_TOML" rc=0 fakeenv-empty
ENVV=()

# --- The pre-push drop-in
hookrepo="$tmp/hookrepo"
new_repo "$hookrepo"
run_hook() { out="$(cd "$hookrepo" && printf '%s\n' "$1" | "$HOOK" upstream https://example.invalid/x.git 2>&1)"; rc=$?; }
run_hook "line"
check "the drop-in skips on a branch without the scan" rc=0 "out~skipped"
mkdir -p "$hookrepo/Tools/Gitleaks"
printf '#!/bin/sh\necho "args: $*"; cat\n' > "$hookrepo/Tools/Gitleaks/scan.sh"
run_hook "line"
check "the drop-in fails when the scan exists but is not executable" rc=1 "out~did NOT run"
chmod +x "$hookrepo/Tools/Gitleaks/scan.sh"
run_hook "refs/heads/a x refs/heads/a y"
check "the drop-in gives the scan the remote name and the push lines" rc=0 "outline~args: --push upstream" "outline~refs/heads/a x refs/heads/a y"

# --- A real `git push`, through the pre-push hook exactly as CONTRIBUTING.md installs it
pushed="$tmp/pushed"
git init -q --bare "$tmp/pushed-remote.git"
new_repo "$pushed"
git -C "$pushed" remote add origin "$tmp/pushed-remote.git"
mkdir -p "$pushed/Tools/Gitleaks" "$pushed/.githooks/pre-push.d"
for f in scan.sh gitleaks.toml pins report.tmpl; do cp "$TOOL_DIR/$f" "$pushed/Tools/Gitleaks/$f"; done
cp "$HOOK" "$pushed/.githooks/pre-push.d/gitleaks"
commit_file "$pushed" readme.txt "hello" "clean"
# The installation block of CONTRIBUTING.md: from the line that sets `hook` to the EOF that ends its here-document.
sed -n '/^hook="$(git rev-parse --git-path hooks)\/pre-push"$/,/^EOF$/p' "$ROOT/CONTRIBUTING.md" > "$tmp/install-pre-push.sh"
(cd "$pushed" && bash "$tmp/install-pre-push.sh") > /dev/null 2>&1
check "the pre-push hook of CONTRIBUTING.md installs" "exec:$pushed/.git/hooks/pre-push"
push() { out="$(cd "$pushed" && git push origin main 2>&1)"; rc=$?; }
remote_head() { git -C "$tmp/pushed-remote.git" rev-parse --verify -q refs/heads/main || echo none; }
push
check "a real push of clean commits is accepted" rc=0
clean_head="$(head_of "$pushed")"
commit_file "$pushed" config.txt "$(secret_line)" "adds a key"
push
check "a real push of a commit with a secret is refused, and sends nothing" \
  "rc=1" "out~config.txt:1 aws-access-token $(head_of "$pushed")" nosecret "remote-at:$clean_head"
git -C "$pushed" reset -q --hard "$clean_head"
commit_file "$pushed" other.txt "words" "clean again"
push
check "a real push of a clean commit after it is accepted" rc=0 "remote-at:$(head_of "$pushed")"

# Tags and trees through a real push
git -C "$pushed" tag -a clean-tag -m "clean"
push_ref() { out="$(cd "$pushed" && git push origin "$1" 2>&1)"; rc=$?; }
push_ref clean-tag
check "a real push of an annotated tag of a clean commit is accepted" rc=0
commit_file "$pushed" tagged.txt "$(secret_line)" "adds a key under a tag"
git -C "$pushed" tag -a secret-tag -m "secret"
push_ref secret-tag
check "a real push of an annotated tag of a commit with a secret is refused, and sends nothing" rc=1 "out~tagged.txt:1 aws-access-token" nosecret "remote-lacks:refs/tags/secret-tag"
push_ref "$(git -C "$pushed" rev-parse 'HEAD^{tree}'):refs/tags/tree-tag"
check "a real push of a tree as a tag is refused, and sends nothing" rc=1 "out~is not a commit" "remote-lacks:refs/tags/tree-tag"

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
check "install.sh installs a tarball whose checksum is the pinned one" irc=0 "exec:$tmp/bin-good/gitleaks"
install_out="$(PRESTOCV_GITLEAKS_PINS="$tmp/bad.pins" PRESTOCV_GITLEAKS_BASE_URL="file://$tmp/download" "$INSTALL" "$tmp/bin-bad" 2>&1)"
install_rc=$?
check "install.sh refuses a tarball whose checksum is not the pinned one, and installs nothing" irc=1 "iout~not installed" "absent:$tmp/bin-bad/gitleaks"
install_out="$(PRESTOCV_GITLEAKS_PINS="$tmp/good.pins" PRESTOCV_GITLEAKS_BASE_URL="file://$tmp/nothing-here" "$INSTALL" "$tmp/bin-none" 2>&1)"
install_rc=$?
check "install.sh fails when it cannot download" irc=1 "iout~cannot download" "absent:$tmp/bin-none/gitleaks"
install_out="$("$INSTALL" 2>&1)"
install_rc=$?
check "install.sh needs a folder" irc=2
# Without a download folder of its own, install.sh fetches over https only, with TLS 1.2 or later (curl is a stand-in that logs).
mkdir -p "$tmp/fake-curl"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" > "$FAKE_CURL_LOG"\nexit 1\n' > "$tmp/fake-curl/curl"
chmod +x "$tmp/fake-curl/curl"
install_out="$(PATH="$tmp/fake-curl:$PATH" FAKE_CURL_LOG="$tmp/curl.log" PRESTOCV_GITLEAKS_PINS="$tmp/good.pins" "$INSTALL" "$tmp/bin-curl" 2>&1)"
install_rc=$?
log="$(cat "$tmp/curl.log" 2>/dev/null)"
check "install.sh downloads over https only, with TLS 1.2 or later" irc=1 "log~--proto =https " "log~--tlsv1.2" "log~https://github.com/gitleaks/gitleaks/releases/download/v9.9.9/"
mkdir -p "$tmp/bin-link"
printf 'untouched\n' > "$tmp/link-target"
ln -s "$tmp/link-target" "$tmp/bin-link/gitleaks"
install_out="$(PRESTOCV_GITLEAKS_PINS="$tmp/good.pins" PRESTOCV_GITLEAKS_BASE_URL="file://$tmp/download" "$INSTALL" "$tmp/bin-link" 2>&1)"
install_rc=$?
check "install.sh does not write through a symlink at the destination" irc=0 "exec:$tmp/bin-link/gitleaks"
check "  and leaves the file the symlink pointed to as it was" "target-untouched"

echo "selftest: $failures failed"
exit $((failures > 0))
