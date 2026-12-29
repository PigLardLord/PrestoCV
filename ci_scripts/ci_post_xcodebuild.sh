#!/usr/bin/env bash
# Xcode Cloud runs this after every xcodebuild action, and a failure here fails the build. The Mac check on the
# Mac mini runs it too (docs/ci.md), with CI_XCODEBUILD_ACTION=build-for-testing and
# CI_PULL_REQUEST_TARGET_BRANCH=main. Every step runs and the script fails at the end, so one build shows all that is wrong.
# Each failed step is named in a line "ci_post_xcodebuild: FAILED: <step>", and the last line says how many steps ran:
# a check that reads this output needs both, because a script that ran no step fails nothing.
# The steps of build-for-testing that do not depend on each other run side by side, each with its own log, at most
# CI_POST_XCODEBUILD_JOBS at a time (6 when unset; 1 runs them one by one). The logs are printed one after the other, in the
# order the steps are listed, once every job has ended; then come the failed steps and the last line. A step that did not
# end counts as failed. Each job's seconds are in its header line. The tests of CVPDFExporter are built beside the other
# steps and run alone once every other step has ended: its renderers print through WebKit against a wall-clock limit, and
# beside the other jobs its tests went from 150 s to 573 s and a print ran out of time. A stop from outside (TERM from the
# gate's watchdog on a hung step, Ctrl-C, HUP) ends the steps still running, with what they started, prints the logs the
# same way, the unfinished steps as "did not end", and fails; a step that had not started is not listed.
#   archive            checks the archive, so one that is wrong never reaches TestFlight, and the trade CVs and the
#                      phrase bank's files it holds (#873): the tests of TradeCVs hold the sources' files to the hashes
#                      the owner approved, and check-archive-trade-forms.sh holds the archive's to the sources', byte
#                      for byte;
#   build-for-testing  checks the Swift against .swift-version (ADR 0026), then runs what ADR 0006 needs on a Mac beyond
#                      the app tests: the package tests, the architecture check
#                      and its self-test (they see the Apple-only branches of the manifests), the self-tests of the archive
#                      check, of the screenshot tools and of the screen walk's runner (with the Mac's own bash and tools),
#                      the check of the store listing (against the target
#                      branch's list of locales still written for 1.0), the tests of PrestoCVApp, and the
#                      builds of the app for macOS and of CVPDFExporterExamples. It
#                      also runs the source checks, which read the repository: the machines that then run the test plan
#                      have only the built products.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ACTION="${CI_XCODEBUILD_ACTION:-}"
steps=0
max_jobs="${CI_POST_XCODEBUILD_JOBS:-6}"

if [ "${CI_XCODEBUILD_EXIT_CODE:-0}" != 0 ]; then
  echo "ci_post_xcodebuild: xcodebuild $ACTION failed with exit code $CI_XCODEBUILD_EXIT_CODE, so there is nothing to check"
  exit 0
fi

case "$max_jobs" in
  ""|*[!0-9]*|0*|????*)
    echo "ci_post_xcodebuild: error: CI_POST_XCODEBUILD_JOBS is '$max_jobs', and it must be a whole number from 1 to 999" >&2
    exit 2
    ;;
esac

# macOS mktemp ignores TMPDIR without a template.
tmp="${TMPDIR:-/tmp}"
LOGS="$(mktemp -d "${tmp%/}/tmp.XXXXXXXXXX")"
trap 'rm -rf "$LOGS"' EXIT
started=$SECONDS

# run_step <id> <command>...: runs the command with its output in $LOGS/<id>.log, and writes its name, its seconds and its exit
# code to $LOGS/<id>.name, .secs and .rc (a step that is killed leaves no .rc). It always returns 0.
run_step() {
  local id="$1" rc=0 begin=$SECONDS
  shift
  echo "$*" > "$LOGS/$id.name"
  { echo "+ $*"; "$@"; } > "$LOGS/$id.log" 2>&1 || rc=$?
  echo "$((SECONDS - begin))" > "$LOGS/$id.secs"
  echo "$rc" > "$LOGS/$id.rc"
}
# throttle: waits until fewer than max_jobs background jobs are running. It ends when one of them does, and every job ends on
# its own (macOS ships bash 3.2, which has no wait -n).
throttle() {
  while [ "$(jobs -rp | wc -l)" -ge "$max_jobs" ]; do sleep 1; done
}
# job <command>...: a step that runs in the background, by itself.
job() { throttle; steps=$((steps + 1)); run_step "$steps" "$@" & }

# stop_tree <pid>: stops the process, then what it started (the parent first, so that it starts nothing new), and prints
# their pids.
stop_tree() {
  local child
  kill -STOP "$1" 2>/dev/null || return 0
  echo "$1"
  for child in $(pgrep -P "$1" || true); do stop_tree "$child"; done
}
# still_running <pid>...: prints the pids whose processes still run; one that ended and is not yet reaped does not.
still_running() {
  local pid
  for pid in "$@"; do
    case "$(ps -o stat= -p "$pid" 2>/dev/null | tr -d ' ')" in "" | Z*) ;; *) echo "$pid" ;; esac
  done
}
# identity <pid>: the pid and the time its process started, to the second; only the pid when no process has it.
identity() {
  echo "$1 $(ps -o lstart= -p "$1" 2>/dev/null | tr -s ' ')"
}
# on_signal <signal> <exit code>: ends the steps still running with all they started, prints the logs, and exits with the
# code. A process still running stop_grace seconds after the TERM, such as one that ignores it, gets KILL. When the signal
# comes while report prints the logs (every job has ended), the printing goes on and the script exits with the code at its
# end.
stop_grace=5
on_signal() {
  # Further signals are ignored from here on: dying between the STOP and the CONT would leave the steps stopped for good.
  trap '' INT TERM HUP
  echo "ci_post_xcodebuild: stopped by $1; the steps still running are ended"
  if [ "$reporting" = 1 ]; then stopped_with="$2"; return; fi
  local pids="" pid running left="$stop_grace" stopped=""
  for pid in $(jobs -rp); do pids="$pids $(stop_tree "$pid")"; done
  # Their identities are read while they are stopped, when no other process can have their pids.
  for pid in $pids; do stopped="$stopped$(identity "$pid")"$'\n'; done
  # A stopped process takes the TERM once it runs again.
  kill -TERM $pids 2>/dev/null || true
  kill -CONT $pids 2>/dev/null || true
  running="$(still_running $pids)"
  while [ -n "$running" ]; do
    if [ "$left" -le 0 ]; then
      # A process that ended meanwhile can have left its pid to a new one, which is not a step's: KILL goes only to a pid
      # that still has the start time it had when it was stopped.
      for pid in $running; do
        if grep -qxF "$(identity "$pid")" <<< "$stopped"; then kill -KILL "$pid" 2>/dev/null || true; fi
      done
      break
    fi
    sleep 1
    left=$((left - 1))
    running="$(still_running $running)"
  done
  report || true
  exit "$2"
}
reporting=0
stopped_with=""
trap 'on_signal SIGINT 130' INT
trap 'on_signal SIGTERM 143' TERM
trap 'on_signal SIGHUP 129' HUP

# wait_for_jobs: waits for every background job, one by one. A bare wait run by a trap, while another wait is interrupted, spun
# on Linux with bash 5.3 and printed "wait: pid N is not a child of this shell" without end; a wait for one pid returns at once
# when the process is no longer a child.
wait_for_jobs() {
  local pid
  for pid in $(jobs -p); do wait "$pid" 2>/dev/null || true; done
}

# report: waits for every job, prints the logs in the order of the steps, then the failed steps and the last line. Fails when
# a step failed or did not end.
report() {
  local id=0 name rc failed=0 failed_names=()
  wait_for_jobs
  reporting=1
  while [ "$id" -lt "$steps" ]; do
    id=$((id + 1))
    name="$(cat "$LOGS/$id.name" 2>/dev/null || echo "step $id")"
    if [ -f "$LOGS/$id.rc" ]; then rc="$(cat "$LOGS/$id.rc")"; else rc="did not end"; fi
    if [ "$rc" = 0 ]; then
      echo "== ok, $(cat "$LOGS/$id.secs") s: $name"
    else
      failed=$((failed + 1)); failed_names+=("$name")
      echo "== FAILED ($rc), $(cat "$LOGS/$id.secs" 2>/dev/null || echo "?") s: $name"
    fi
    cat "$LOGS/$id.log" 2>/dev/null || true
  done
  for name in ${failed_names[@]+"${failed_names[@]}"}; do echo "ci_post_xcodebuild: FAILED: $name"; done
  echo "ci_post_xcodebuild: ${ACTION:-no action} took $((SECONDS - started)) s with the steps side by side"
  echo "ci_post_xcodebuild: ${ACTION:-no action} ran $steps steps, $failed failed"
  [ "$failed" -eq 0 ]
}

case "$ACTION" in
  archive)
    archive="${CI_ARCHIVE_PATH:?ci_post_xcodebuild: CI_ARCHIVE_PATH is not set}"
    job "$ROOT/Tools/Release/check-archive.sh" "$archive"
    # A trade CV or a phrase bank file the owner did not approve never ships (#873). The whole package runs, not a filter
    # that a renamed test would leave matching nothing: its approved lists and token keys (TradeCVsBundledTests) read the
    # files of this checkout, which the archive was built from, and the next step reads the files the archive holds.
    job swift test --package-path "$ROOT/TradeCVs"
    job "$ROOT/Tools/Release/check-archive-trade-forms.sh" "$archive"
    ;;
  build-for-testing)
    job "$ROOT/Tools/check-toolchain.sh"
    # The exporter's tests are built first, as their run waits for it and for every other step (at the end).
    job swift build --build-tests --package-path "$ROOT/CVPDFExporter"
    for package in DiagnosticLogging DiagnosticTrace PrestoCVCore CVGeneratorAI; do
      job swift test --package-path "$ROOT/$package"
    done
    # The source checks hold the listing's pendingLocales (the locales still written for 1.0) to the target branch's list: it
    # may only shrink. The checks read the target branch's ref from PRESTOCV_TARGET_REF; a checkout without that ref compares
    # the listing with an empty list, as the baseline below, and fails the look's pending list with the command to fetch the
    # ref; a run with no pull request compares with nothing.
    if [ -n "${CI_PULL_REQUEST_TARGET_BRANCH:-}" ]; then export PRESTOCV_TARGET_REF="origin/$CI_PULL_REQUEST_TARGET_BRANCH"; fi
    job swift test --package-path "$ROOT/Tools/SourceChecks"
    # On a pull request the baseline may only shrink, so it is compared with the target branch's. When the checkout has
    # no such branch, the comparison is with an empty baseline.
    check_args=()
    if [ -n "${CI_PULL_REQUEST_TARGET_BRANCH:-}" ]; then
      baseline="$LOGS/target-baseline.json"
      git -C "$ROOT" show "origin/$CI_PULL_REQUEST_TARGET_BRANCH:Tools/ArchitectureCheck/baseline.json" > "$baseline" 2>/dev/null \
        || echo "[]" > "$baseline"
      check_args=(--against "$baseline")
    fi
    # The self-test runs the checker that the check builds, so the two go in this order, in one job. The archive check
    # itself runs on the archive, after the merge; its self-test runs here, on every pull request.
    throttle
    first=$((steps + 1))
    steps=$((steps + 2))
    (
      run_step "$first" "$ROOT/Tools/ArchitectureCheck/check.sh" ${check_args[@]+"${check_args[@]}"}
      run_step "$((first + 1))" "$ROOT/Tools/ArchitectureCheck/selftest.sh"
    ) &
    job "$ROOT/Tools/Release/check-archive-selftest.sh"
    # The screenshot tool erases simulators: its guards (reserved name, one run at a time, put back on every way out) are
    # tested here on fake tools.
    job "$ROOT/Tools/Release/store-screenshots-selftest.sh"
    # The captions are paired with the six screenshots by position: the composer must refuse any other number, a capture of the
    # wrong size and a folder it would leave stale (the listing's six captions are checked by the source checks above).
    job "$ROOT/Tools/Release/compose-store-screenshots-selftest.sh"
    # The screen walk's runner and watcher run on a Mac, whose bash 3.2 and BSD tools the Linux check does not have (bash 3.2
    # cannot read a case statement inside $( ), and finds out only when it runs it): their self-test runs here too.
    job "$ROOT/Tools/ScreenWalk/selftest.sh"
    job swift test --package-path "$ROOT/PrestoCVApp"
    # The app is built for its second platform (docs/architecture/modules.md): the test plans run it on iOS only. Its derived
    # data is in the logs' folder, which is removed at the end, and no other job builds with xcodebuild.
    job xcodebuild build -project "$ROOT/PrestoCV.xcodeproj" -scheme PrestoCV -destination 'generic/platform=macOS' \
        -derivedDataPath "$LOGS/mac-build" CODE_SIGNING_ALLOWED=NO -quiet
    # The exporter's demos, apart from the library (R14); they use the legacy exporter, Apple hosts only.
    job swift build --package-path "$ROOT/CVPDFExporterExamples"
    # The exporter's tests run alone (see the top). The script waits for them in the background, as for the other steps,
    # so that a stop from outside ends them at once.
    wait_for_jobs
    steps=$((steps + 1))
    run_step "$steps" swift test --skip-build --package-path "$ROOT/CVPDFExporter" &
    wait_for_jobs
    ;;
  *)
    echo "ci_post_xcodebuild: action '$ACTION' has nothing to check"
    ;;
esac
if report; then status=0; else status=1; fi
exit "${stopped_with:-$status}"
