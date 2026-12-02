#!/usr/bin/env bash
# The checks of the push scan (ADR 0042), what `Tools/check-linux.sh` and the CI job `secrets` run: the self-test of
# scan.sh and install.sh, then the scan of the whole history with the same rules. Both run; either one failing fails this.
set -uo pipefail
TOOL_DIR="$(cd "$(dirname "$0")" && pwd)"
failed=0
echo "+ Tools/Gitleaks/selftest.sh"
"$TOOL_DIR/selftest.sh" || failed=1
echo "+ Tools/Gitleaks/scan.sh --history"
"$TOOL_DIR/scan.sh" --history || failed=1
exit "$failed"
