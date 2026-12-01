#!/usr/bin/env bash
# The secret scan of the staged changes (ADR 0041): it refuses a commit that would put a key, a certificate, a token or
# an environment file into the repository, which is public. It reads what is being committed, the index, through git:
# a file that is only in the working tree does not count. Where no hook calls it (a checkout without the hook of
# CONTRIBUTING.md, "Checks before each commit"), run it by hand from the checkout's root after `git add`:
# `Tools/SourceChecks/pre-commit.sh`.
set -euo pipefail
PACKAGE="$(git rev-parse --show-toplevel)/Tools/SourceChecks"
# The build runs without the variables that git exports to its hooks (GIT_DIR, GIT_INDEX_FILE and the rest of git's own
# list, the configuration given with `git -c` included), so that nothing SwiftPM runs works on this repository. The scan
# keeps them, so that the index of a `git commit <paths>` is the one it reads, and it runs in the hook's directory,
# against which git may give that index as a relative path. Each step is chained with &&: `set -e` does not reach into
# the command substitution, and a failed build must stop the hook.
BIN="$(
  REPOSITORY_VARIABLES="$(git rev-parse --local-env-vars)" &&
    # Split on purpose: git prints one variable name per line.
    unset $REPOSITORY_VARIABLES &&
    swift build --package-path "$PACKAGE" --product secret-scan -q >&2 &&
    swift build --package-path "$PACKAGE" --show-bin-path
)"
exec "$BIN/secret-scan" --staged
