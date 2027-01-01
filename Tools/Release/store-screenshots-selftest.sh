#!/usr/bin/env bash
# Self-test of store-screenshots.sh. It runs the script with fake xcrun, xcodebuild and swiftc, which only record what they
# are asked to do, so that no simulator is touched. The script erases the simulators it uses, and must:
#   - erase only simulators whose name is reserved to it ("PrestoCV store ..."),
#   - check its arguments before it takes the lock or touches a simulator,
#   - unless it only composes, check before it builds that the StoreScreenshots plan runs the test of each language asked
#     for in the new app's UI-test target, and after it builds ask Xcode which tests the plan runs and refuse before any
#     capture when one of those tests is not among them, and else refuse at once, naming what is missing,
#   - refuse to run while another run holds the simulators and the work folder, and take over the lock of a run that ended,
#     unless the capture of that run is still going,
#   - put the simulator back (status bar cleared, shut down) and release the lock on every way out: the end, a failure
#     and a signal, which stops the capture at once,
#   - leave no capture of an earlier run to be composed: a capture run starts by removing the captures it will replace,
#     so a run that fails at any step (the arguments' runtime, the build, the simulator, the test, the export) leaves none
#     of its languages, and --compose-only composes only a complete set; the captures of a language are put in place
#     whole, by a rename, so that a copy that fails leaves no file of that language; and a run that is killed (no chance to
#     clean up) leaves the captures of the languages it had finished, and none of the language it was in or of those after
#     it, so that a --compose-only accepts only a language that is whole,
#   - capture each language in the language and region of its people, Spain and Portugal apart from Latin America and
#     Brazil, hand its test the app's texts in that variety, and agree with the composer on the varieties that have
#     captures of their own,
#   - run its tests where Xcode enforces their time allowance: the plan turns test timeouts on.
#
#   Tools/Release/store-screenshots-selftest.sh
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/store-screenshots.sh"
T="$(mktemp -d)"
LIVE=""
cleanup() { [ -z "$LIVE" ] || kill "$LIVE" 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
pass=0; fail=0

BIN="$T/bin"; LOG="$T/calls.log"; COMPOSED="$T/composed.log"; DEVICES="$T/devices.json"
mkdir -p "$BIN" "$T/tmp"
mkfifo "$T/block" "$T/ready"
XB_LOG="$T/xcodebuild.log"
export PATH="$BIN:$PATH" TMPDIR="$T/tmp" FAKE_LOG="$LOG" FAKE_XCODEBUILD_LOG="$XB_LOG" FAKE_COMPOSED="$COMPOSED" FAKE_TEXTS="$T/texts.log" FAKE_DEVICES="$DEVICES" FAKE_BLOCK="$T/block"
LOCK="$TMPDIR/prestocv-store-screenshots/lock"
OUT_DIR="$T/out"

# The tools the script calls. xcrun records every call; the others make what the script reads from them.
cat > "$BIN/xcrun" <<'FAKE'
#!/usr/bin/env bash
echo "xcrun $*" >> "$FAKE_LOG"
case "$1 $2" in
    "simctl list")
        case "$3" in
            devices) cat "$FAKE_DEVICES" ;;
            devicetypes) echo '{"devicetypes":[{"name":"iPhone 17 Pro Max","identifier":"type-iphone"},{"name":"iPad Pro 13-inch (M5)","identifier":"type-ipad"}]}' ;;
            runtimes) echo '{"runtimes":[{"platform":"iOS","isAvailable":true,"version":"27.0","identifier":"runtime-27"}]}' ;;
        esac ;;
    "simctl create") echo NEW-UDID ;;
    "simctl erase") [ "${FAKE_FAIL_ON:-}" != erase ] || exit 1 ;;
    "simctl spawn")
        # The keyboard's flag reads back as it was written, unless FAKE_FAIL_ON=intro: a write that did not take
        case "$*" in
            *" defaults read com.apple.keyboard.preferences DidShowContinuousPathIntroduction") [ "${FAKE_FAIL_ON:-}" = intro ] || echo 1 ;;
        esac ;;
    "xcresulttool export")
        # The screenshots the test attached: six, or FAKE_ATTACHMENTS of them, named <language>-NN as the test names them
        while [ $# -gt 0 ]; do
            case "$1" in --path) bundle="$2" ;; --output-path) out="$2" ;; esac
            shift
        done
        mkdir -p "$out"; language="$(cat "$bundle/language")"; entries=""
        for number in $(seq 1 "${FAKE_ATTACHMENTS:-6}"); do
            file="$(printf '%s-%02d.png' "$language" "$number")"; echo "png of $file" > "$out/$file"
            entries="$entries${entries:+,}{\"suggestedHumanReadableName\":\"$(printf '%s-%02d' "$language" "$number")_0_ABC.png\",\"exportedFileName\":\"$file\"}"
        done
        # FAKE_LOSE_FILE=N: the manifest names the Nth screenshot but its file is not there, so the copy fails half way
        [ -z "${FAKE_LOSE_FILE:-}" ] || rm -f "$out/$(printf '%s-%02d.png' "$language" "$FAKE_LOSE_FILE")"
        echo "[{\"attachments\":[$entries]}]" > "$out/manifest.json" ;;
esac
exit 0
FAKE
cat > "$BIN/xcodebuild" <<'FAKE'
#!/usr/bin/env bash
# The tests are those of the PrestoCV scheme's StoreScreenshots plan, and each run is the one test of a language in the
# new app's UI-test target: any other scheme, plan, target or test is not the screenshots' test, and fails as Xcode would
echo "xcodebuild $*" >> "$FAKE_XCODEBUILD_LOG"
case " $* " in *" -scheme PrestoCV "*) ;; *) echo "fake xcodebuild: not the PrestoCV scheme: $*" >&2; exit 4 ;; esac
case " $* " in *" -testPlan StoreScreenshots "*) ;; *) echo "fake xcodebuild: not the StoreScreenshots plan: $*" >&2; exit 4 ;; esac
case " $* " in
    *" -enumerate-tests "*)
        # Xcode's list of the tests of the plan, as flat JSON written to the output path: the tests of the screenshots among
        # others, less those named in FAKE_ENUM_MISSING (a test missing from the plan or the target); FAKE_ENUM=errors has the
        # enumeration report an error, FAKE_ENUM=noplan has no value for the plan, FAKE_ENUM=fail has it fail; FAKE_ENUM=nullerrors,
        # objecterrors and plainnames write a list of another shape (errors null or an object, tests as bare names)
        [ "${FAKE_ENUM:-}" != fail ] || { echo "error: could not enumerate the tests" >&2; exit 65; }
        while [ $# -gt 0 ]; do [ "$1" != -test-enumeration-output-path ] || out="$2"; shift; done
        python3 -I - "$out" "${FAKE_ENUM:-}" "${FAKE_ENUM_MISSING:-}" <<'PY'
import json, sys
out, mode, missing = sys.argv[1], sys.argv[2], sys.argv[3].split(",")
name = lambda test: {"identifier": "PrestoCVNextUITests/%s()" % test}
shots = ["StoreScreenshotsUITests/test" + language for language in
         ("English", "German", "Spanish", "SpanishOfSpain", "French", "Italian", "Portuguese", "PortugueseOfPortugal")]
enabled = [name(test) for test in ["CVListUITests/testListShowsRowsInOrder"] + shots if test.split("/test")[-1] not in missing]
value = {"testPlan": "StoreScreenshots", "enabledTests": enabled, "disabledTests": [name("CVListUITests/testDuplicateAddsARow")]}
document = {"errors": ["the enumeration found a problem"] if mode == "errors" else [], "values": [] if mode == "noplan" else [value]}
if mode in ("nullerrors", "objecterrors"):
    document["errors"] = None if mode == "nullerrors" else {}
if mode == "plainnames":
    value["enabledTests"] = [test["identifier"] for test in enabled]
json.dump(document, open(out, "w"), indent=2)
PY
        ;;
    *" build-for-testing "*) [ "${FAKE_FAIL_ON:-}" != build ] || { echo "error: the build failed" >&2; exit 1; } ;;
    *" test-without-building "*)
        # The test needs the app's texts in its environment
        [ -n "${TEST_RUNNER_STORE_SCREENSHOT_STRINGS:-}" ] || { echo "no TEST_RUNNER_STORE_SCREENSHOT_STRINGS" >&2; exit 3; }
        language=""
        for argument in "$@"; do
            case "$argument" in
                -only-testing:PrestoCVNextUITests/StoreScreenshotsUITests/testEnglish) language=en ;;
                -only-testing:PrestoCVNextUITests/StoreScreenshotsUITests/testGerman) language=de ;;
                -only-testing:PrestoCVNextUITests/StoreScreenshotsUITests/testSpanish) language=es ;;
                -only-testing:PrestoCVNextUITests/StoreScreenshotsUITests/testSpanishOfSpain) language=es-ES ;;
                -only-testing:PrestoCVNextUITests/StoreScreenshotsUITests/testFrench) language=fr ;;
                -only-testing:PrestoCVNextUITests/StoreScreenshotsUITests/testItalian) language=it ;;
                -only-testing:PrestoCVNextUITests/StoreScreenshotsUITests/testPortuguese) language=pt ;;
                -only-testing:PrestoCVNextUITests/StoreScreenshotsUITests/testPortugueseOfPortugal) language=pt-PT ;;
                -only-testing:*) echo "fake xcodebuild: no such test: ${argument#-only-testing:}" >&2; exit 4 ;;
            esac
        done
        [ -n "$language" ] || { echo "fake xcodebuild: no test of a language was named" >&2; exit 4; }
        # The language, with one text the test was handed: "Send or save PDF" tells the varieties of Portuguese apart, and
        # the way to answer questions those of Spanish
        python3 -I - "$language" "$TEST_RUNNER_STORE_SCREENSHOT_STRINGS" >> "$FAKE_TEXTS" <<'PY'
import base64, json, sys
texts = json.loads(base64.b64decode(sys.argv[2]))
print(sys.argv[1], texts["start.coach"], texts["export.share"], sep="|")
PY
        while [ $# -gt 0 ]; do [ "$1" != -resultBundlePath ] || { mkdir -p "$2"; echo "$language" > "$2/language"; }; shift; done
        echo $$ > "${FAKE_CHILD_PID:-/dev/null}"
        # A signal reaches the script while the test runs: the test goes on for 5 s unless the script stops it, and a test
        # that reaches its end writes FAKE_ENDED. The test misses the first TERM to its group, as a process does that forks
        # at that very moment (it did on a Mac), so that the script has to ask again
        [ "${FAKE_SIGNAL:-}" != term ] || {
            trap 'trap - TERM' TERM; kill -TERM "$PPID"; sleep 5; sleep 5; echo ended > "${FAKE_ENDED:-/dev/null}"
        }
        # A test that is still running when the script is killed
        [ "${FAKE_HANG:-}" != 1 ] || { echo started > "$FAKE_READY"; read -t 60 <> "$FAKE_BLOCK"; }
        # The same, in the test of one language (FAKE_HANG_ON=de): the tests of the languages before it have ended
        [ -z "${FAKE_HANG_ON:-}" ] || [ "$FAKE_HANG_ON" != "$language" ] || { echo started > "$FAKE_READY"; read -t 60 <> "$FAKE_BLOCK"; }
        [ "${FAKE_FAIL_ON:-}" != test ] || exit 1 ;;
esac
exit 0
FAKE
# The composer the script builds: it only records that it ran, and with what
cat > "$BIN/swiftc" <<'FAKE'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do
    [ "$1" != -o ] || { printf '#!/bin/sh\necho "compose $*" >> "$FAKE_COMPOSED"\nexit 0\n' > "$2"; chmod +x "$2"; }
    shift
done
FAKE
chmod +x "$BIN/xcrun" "$BIN/xcodebuild" "$BIN/swiftc"

# The simulators the Mac has: the ones of the tool, and one of someone else's
write_devices() {
    printf '{"devices":{"runtime-27":[{"name":"PrestoCV store iphone","udid":"OWN-UDID"},{"name":"PrestoCV store ipad","udid":"OWN-IPAD-UDID"},{"name":"MyTests iphone","udid":"THEIR-UDID"}]}}' > "$DEVICES"
}

# run <environment assignments>... -- <arguments of the script>...; sets OUT and RC, and LOG holds the calls to xcrun
run() {
    local env=()
    while [ "$1" != -- ]; do env+=("$1"); shift; done; shift
    : > "$LOG"; : > "$XB_LOG"; : > "$COMPOSED"; : > "$FAKE_TEXTS"; write_devices
    OUT="$(env ${env[@]+"${env[@]}"} "$SCRIPT" --output "$OUT_DIR" --devices iphone --languages en "$@" 2>&1 < /dev/null)"; RC=$?
}

# expect <name> <description of what failed> <test command...>
expect() {
    local name="$1" what="$2"; shift 2
    if "$@"; then pass=$((pass+1)); echo "ok   $name"; return; fi
    fail=$((fail+1)); echo "FAIL $name: $what"; sed 's/^/     /' <<< "$OUT"; sed 's/^/     calls: /' "$LOG"
}
called() { grep -qxF "xcrun $1" "$LOG"; }
not_called() { ! grep -qF "$1" "$LOG"; }
# The last two calls of a run that put the simulator back
put_back() { [ "$(tail -n 2 "$LOG")" = "$(printf 'xcrun simctl status_bar %s clear\nxcrun simctl shutdown %s' "$1" "$1")" ]; }
no_lock() { [ ! -e "$LOCK" ] && [ ! -e "$LOCK.takeover" ]; }
no_calls() { [ ! -s "$LOG" ]; }
composed() { [ -s "$COMPOSED" ]; }
not_composed() { [ ! -s "$COMPOSED" ]; }
says() { grep -qF -- "$1" <<< "$OUT"; }
# The captures of a language on a device, as the composer reads them
captures() { ls "$OUT_DIR/captures/$1/$2" 2>/dev/null | tr '\n' ' '; }
six="01.png 02.png 03.png 04.png 05.png 06.png "
# No half-made set of captures is left next to the sets: the copy of a language is made aside and renamed
no_partial() { [ -z "$(find "$OUT_DIR/captures" -name '*.partial' 2>/dev/null)" ]; }
# put_captures <device> <language> <count>: the captures of an earlier run
put_captures() {
    local dir="$OUT_DIR/captures/$1/$2" number
    mkdir -p "$dir"
    for number in $(seq 1 "$3"); do echo "old capture" > "$dir/$(printf '%02d' "$number").png"; done
}
# No capture of an earlier run (put_captures) is left, in any language
no_old_capture() { ! grep -rqF "old capture" "$OUT_DIR/captures" 2>/dev/null; }
# The process of a test that was left running is gone
gone() { ! kill -0 "$(cat "$1" 2>/dev/null)" 2>/dev/null; }

# 1. A run to the end erases its own simulator, puts it back, leaves no lock, and composes the six captures it took
rm -rf "$OUT_DIR"
run -- --simulator-prefix "PrestoCV store"
expect "a run to the end" "exit $RC" [ "$RC" = 0 ]
expect "  erases its own simulator" "no erase of OWN-UDID" called "simctl erase OWN-UDID"
expect "  puts it back" "the last calls are not the clearing of the status bar and the shutdown" put_back OWN-UDID
expect "  leaves no lock" "$LOCK is left" no_lock
expect "  exports the six screenshots" "the captures are: $(captures iphone en)" [ "$(captures iphone en)" = "$six" ]
expect "  leaves no half-made set" "a .partial is left" no_partial
expect "  composes them" "the composer did not run" composed
# simctl takes an ISO 8601 date-time with fractional seconds and reads it in the simulator's time zone, so that the offset must
# be the one of the Mac on that day: a date makes the iPad's bar the same in every capture, and 09:41 is the local time of it.
# The day is the one the composer writes again in each language (statusBarDay), so the two must agree.
COMPOSER="$HERE/compose-store-screenshots.swift"
DAY="$(sed -n 's/^let statusBarDay = "\([0-9-]*\)"$/\1/p' "$COMPOSER")"
expect "  the composer names the day of the status bar" "no statusBarDay in $COMPOSER" [ -n "$DAY" ]
fixed_clock() { grep -qE "^xcrun simctl status_bar OWN-UDID override --time ${DAY}T09:41:00\.000[+-][0-9]{2}:[0-9]{2} " "$LOG"; }
expect "  sets the clock to the composer's day at 9:41 local time" "the override has no ISO date-time at 09:41 on ${DAY:-?}" fixed_clock
# The keyboard's first-use intro covers its Done bar on an erased iOS 26 simulator. Its flag is written where the keyboard
# reads it, once the simulator has booted (a write before the boot is lost with the erase), and before it boots again (the
# keyboard reads it at boot); it is read back after that boot.
INTRO="simctl spawn OWN-UDID defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool YES"
INTRO_READ="simctl spawn OWN-UDID defaults read com.apple.keyboard.preferences DidShowContinuousPathIntroduction"
intro_between_the_boots() {
    awk -v intro="xcrun $INTRO" -v read_back="xcrun $INTRO_READ" '
        $0 == "xcrun simctl bootstatus OWN-UDID -b" { booted++ }
        $0 == intro && booted == 1 { written = 1 }
        $0 == "xcrun simctl shutdown OWN-UDID" && written { shut = 1 }
        $0 == read_back && shut && booted == 2 { checked = 1 }
        END { exit !checked }' "$LOG"
}
expect "  marks the keyboard's first-use intro as seen where the keyboard reads it" "no $INTRO" called "$INTRO"
expect "    after the first boot, before the simulator boots again, and reads it back after that boot" \
    "the write is not between the two boots, or it is not read back after the second" intro_between_the_boots
expect "    and in no domain the keyboard does not read" "com.apple.keyboard.ContinuousPath was written" \
    not_called "com.apple.keyboard.ContinuousPath "

# 2. The name of the simulators is reserved to the tool: another name is refused before anything is erased
run -- --simulator-prefix "MyTests"
expect "a prefix that is not reserved" "exit $RC, want 2" [ "$RC" = 2 ]
expect "  erases nothing" "something was erased" not_called "simctl erase"
expect "  says why" "no mention of the reserved name" says "PrestoCV store"
run -- --simulator-prefix "PrestoCV storefront"
expect "a prefix that only starts like the reserved name" "exit $RC, want 2" [ "$RC" = 2 ]

# 3. A run that holds the simulators and the work folder is not disturbed by another
sleep 60 & LIVE=$!
mkdir -p "$LOCK"; echo "$LIVE" > "$LOCK/pid"
run -- --simulator-prefix "PrestoCV store"
expect "a lock held by a run that is alive" "exit $RC, want 75" [ "$RC" = 75 ]
expect "  touches no simulator" "xcrun was called" no_calls
expect "  keeps the lock" "the lock of the other run is gone" [ -d "$LOCK" ]
kill "$LIVE" 2>/dev/null; { wait "$LIVE"; } 2>/dev/null; LIVE=""

# 4. The lock of a run that ended (killed without a chance to clean up) is taken over
( exit 0 ) & ended=$!; wait "$ended"
rm -rf "$LOCK"; mkdir -p "$LOCK"; echo "$ended" > "$LOCK/pid"
run -- --simulator-prefix "PrestoCV store"
expect "a lock left by a run that ended" "exit $RC" [ "$RC" = 0 ]
expect "  is released at the end" "$LOCK is left" no_lock

# 5. A failure on the way (the erase fails) still puts the simulator back and releases the lock
run FAKE_FAIL_ON=erase -- --simulator-prefix "PrestoCV store"
expect "a failure while the simulator is prepared" "exit $RC, want a failure" [ "$RC" != 0 ]
expect "  puts the simulator back" "the last calls are not the clearing of the status bar and the shutdown" put_back OWN-UDID
expect "  leaves no lock" "$LOCK is left" no_lock

# 6. A signal (the fake test run terminates the script, as an interrupted run would be) does the same, and stops the test
#    that is running at once: the fake test goes on for 5 s, and a script that waits for it to end has not stopped it. The
#    test's own end marker says whether it ended before the script did: a time limit on the whole run fails on a busy host
rm -f "$T/child.pid" "$T/test.ended"
run FAKE_SIGNAL=term FAKE_CHILD_PID="$T/child.pid" FAKE_ENDED="$T/test.ended" -- --simulator-prefix "PrestoCV store"
expect "a signal during the test run" "exit $RC, want 143" [ "$RC" = 143 ]
expect "  puts the simulator back" "the last calls are not the clearing of the status bar and the shutdown" put_back OWN-UDID
expect "  leaves no lock" "$LOCK is left" no_lock
expect "  does not wait for the test to end" "the test ran to its end before the script ended" [ ! -e "$T/test.ended" ]
expect "  stops the test" "the test $(cat "$T/child.pid" 2>/dev/null) is still running" gone "$T/child.pid"

# 7. The arguments are checked first: before the lock is taken, and before any simulator is touched
check_refused() {
    local name="$1" message="$2"; shift 2
    rm -rf "$LOCK"; run -- "$@"
    expect "$name" "exit $RC, want 2" [ "$RC" = 2 ]
    expect "  says why" "no mention of $message" says "$message"
    expect "  touches no simulator" "xcrun was called" no_calls
    expect "  takes no lock" "$LOCK is left" no_lock
}
check_refused "a listing that does not exist" "no-such-listing.md" --listing "$T/no-such-listing.md"
check_refused "  also to compose only" "no-such-listing.md" --compose-only --listing "$T/no-such-listing.md"
check_refused "a language that is not known" "xx" --languages en,xx
check_refused "no language at all" "languages" --languages ""
check_refused "a device that is not known" "tablet" --devices iphone,tablet
check_refused "a version of iOS that is not a number" "abc" --ios abc
check_refused "a missing value" "--output" --output
rm -rf "$LOCK"; run -- --ios 26
expect "an iOS that has no runtime on the Mac" "exit $RC, want 2" [ "$RC" = 2 ]
expect "  says why" "no mention of the version" says "iOS 26"
expect "  erases nothing" "something was erased" not_called "simctl erase"
expect "  leaves no lock" "$LOCK is left" no_lock
# A bad argument is refused as such while another run holds the lock, not turned away with the 75 of the lock
sleep 60 & LIVE=$!
rm -rf "$LOCK"; mkdir -p "$LOCK"; echo "$LIVE" > "$LOCK/pid"
run -- --languages xx
expect "a bad argument while another run holds the lock" "exit $RC, want 2" [ "$RC" = 2 ]
kill "$LIVE" 2>/dev/null; { wait "$LIVE"; } 2>/dev/null; LIVE=""; rm -rf "$LOCK"

# 8. A test that fails leaves no capture of an earlier run to be composed, exports none of its own, and ends the run:
#    the second device and the composer are skipped
rm -rf "$OUT_DIR"; put_captures iphone en 6
run FAKE_FAIL_ON=test -- --devices iphone,ipad
expect "a test that fails" "exit $RC, want a failure" [ "$RC" != 0 ]
expect "  leaves no capture of that language" "the captures are: $(captures iphone en)" [ -z "$(captures iphone en)" ]
expect "  does not compose" "the composer ran" not_composed
expect "  skips the second device" "the iPad was used" not_called "OWN-IPAD-UDID"
expect "  puts the simulator back" "the last calls are not the clearing of the status bar and the shutdown" put_back OWN-UDID
expect "  leaves no lock" "$LOCK is left" no_lock

# 9. A test that attached fewer than the six screenshots fails the run, and keeps none of them
rm -rf "$OUT_DIR"
run FAKE_ATTACHMENTS=5 -- --simulator-prefix "PrestoCV store"
expect "a test that attached five screenshots" "exit $RC, want a failure" [ "$RC" != 0 ]
expect "  says how many" "no mention of 5 of the 6" says "5 of the 6"
expect "  keeps none" "the captures are: $(captures iphone en)" [ -z "$(captures iphone en)" ]
expect "  leaves no half-made set" "a .partial is left" no_partial
expect "  does not compose" "the composer ran" not_composed
# The sixth screenshot is named by the result bundle but cannot be copied: the five before it are not kept
rm -rf "$OUT_DIR"; put_captures iphone en 6
run FAKE_LOSE_FILE=6 -- --simulator-prefix "PrestoCV store"
expect "a screenshot that cannot be copied" "exit $RC, want a failure" [ "$RC" != 0 ]
expect "  keeps none of the language's captures" "the captures are: $(captures iphone en)" [ -z "$(captures iphone en)" ]
expect "  leaves no half-made set" "a .partial is left" no_partial
expect "  does not compose" "the composer ran" not_composed
expect "  puts the simulator back" "the last calls are not the clearing of the status bar and the shutdown" put_back OWN-UDID

# 10. --compose-only composes a complete set of captures, and only that
rm -rf "$OUT_DIR"; put_captures iphone en 5
run -- --compose-only
expect "captures with the sixth missing" "exit $RC, want a failure" [ "$RC" != 0 ]
expect "  names the missing capture" "no mention of iphone/en/06.png" says "iphone/en/06.png"
expect "  does not compose" "the composer ran" not_composed
expect "  touches no simulator" "xcrun was called" no_calls
expect "  leaves no lock" "$LOCK is left" no_lock
put_captures iphone en 6
run -- --compose-only
expect "a complete set of captures" "exit $RC" [ "$RC" = 0 ]
expect "  composes them" "the composer did not run" composed
expect "  touches no simulator" "xcrun was called" no_calls
expect "  leaves no lock" "$LOCK is left" no_lock
# A language or a device that was not captured is asked for, and refused
run -- --compose-only --languages de
expect "a language without captures" "exit $RC, want a failure" [ "$RC" != 0 ]
expect "  does not compose" "the composer ran" not_composed
run -- --compose-only --devices iphone,ipad
expect "a device without captures" "exit $RC, want a failure" [ "$RC" != 0 ]
expect "  does not compose" "the composer ran" not_composed

# 11. After the script is killed (no chance to clean up) its capture keeps running, and the next run must not take the
#     simulator from it: the lock is taken over only when no capture of the dead run is left
rm -rf "$LOCK" "$OUT_DIR" "$T/child.pid"; write_devices
exec 7<>"$T/ready"
FAKE_HANG=1 FAKE_READY="$T/ready" FAKE_CHILD_PID="$T/child.pid" "$SCRIPT" --output "$OUT_DIR" --devices iphone --languages en \
    > /dev/null 2>&1 < /dev/null &
killed=$!
read -t 60 -u 7 started   # the capture has started
kill -9 "$killed"; { wait "$killed"; } 2>/dev/null
child="$(cat "$T/child.pid" 2>/dev/null)"
run -- --simulator-prefix "PrestoCV store"
expect "a capture of a run that was killed" "exit $RC, want 75" [ "$RC" = 75 ]
expect "  says that it is still running" "no mention of the capture $child" says "$child"
expect "  touches no simulator" "xcrun was called" no_calls
expect "  keeps the lock" "the lock is gone" [ -d "$LOCK" ]
kill "$child" 2>/dev/null
exec 7>&-
# The same lock, once the capture has ended too, is taken over
( exit 0 ) & ended=$!; wait "$ended"
echo "$ended" > "$LOCK/pid"; echo "$ended" > "$LOCK/child"
run -- --simulator-prefix "PrestoCV store"
expect "a lock whose capture has ended too" "exit $RC" [ "$RC" = 0 ]
expect "  is released at the end" "$LOCK is left" no_lock
# A takeover that is going on is not joined by a second one
mkdir -p "$LOCK" "$LOCK.takeover"; echo "$ended" > "$LOCK/pid"
run -- --simulator-prefix "PrestoCV store"
expect "a lock that another run is taking over" "exit $RC, want 75" [ "$RC" = 75 ]
expect "  touches no simulator" "xcrun was called" no_calls
rm -rf "$LOCK" "$LOCK.takeover"

# 12. A run that fails before its test has run (no runtime for --ios, the build, the preparation of the simulator) must not
#     leave the captures of an earlier run either: the run removes the captures it will replace before the first step that
#     can fail, and a --compose-only after it refuses. The captures of a language the run was not asked for are not its own.
failed_early() {
    local name="$1"; shift
    rm -rf "$OUT_DIR"; put_captures iphone en 6; put_captures iphone de 6
    run "$@"
    expect "$name" "exit $RC, want a failure" [ "$RC" != 0 ]
    expect "  leaves no capture of that language" "the captures are: $(captures iphone en)" [ -z "$(captures iphone en)" ]
    expect "  leaves the captures of another language" "the captures are: $(captures iphone de)" [ "$(captures iphone de)" = "$six" ]
    expect "  leaves no half-made set" "a .partial is left" no_partial
    expect "  leaves no lock" "$LOCK is left" no_lock
    run -- --compose-only
    expect "  and a --compose-only after it" "exit $RC, want a failure" [ "$RC" != 0 ]
    expect "    does not compose" "the composer ran" not_composed
}
failed_early "a Mac with no runtime of the iOS asked for" -- --ios 26
failed_early "a build that fails" FAKE_FAIL_ON=build --
failed_early "a simulator that cannot be prepared" FAKE_FAIL_ON=erase --
failed_early "a simulator whose keyboard intro is not marked as seen" FAKE_FAIL_ON=intro --
run FAKE_FAIL_ON=intro --
expect "  says why" "no mention of the keyboard's intro" says "the keyboard's first-use intro could not be marked as seen"
# A run that only composes removes nothing
rm -rf "$OUT_DIR"; put_captures iphone en 6
run -- --compose-only
expect "a --compose-only run" "exit $RC" [ "$RC" = 0 ]
expect "  keeps the captures" "the captures are: $(captures iphone en)" [ "$(captures iphone en)" = "$six" ]

# 13. A run that is killed (no chance to clean up) while it captures leaves the captures of the languages it had finished,
#     and none of the language it was in, or of those after it, however old: the captures of the earlier run were removed
#     when the run began, and a language is put in place whole, by a rename. A --compose-only after it accepts the
#     languages that are whole, and refuses the others.
killed_in() {
    local name="$1" language="$2"
    rm -rf "$LOCK" "$OUT_DIR" "$T/child.pid"; write_devices
    put_captures iphone en 6; put_captures iphone de 6
    exec 7<>"$T/ready"
    FAKE_HANG_ON="$language" FAKE_READY="$T/ready" FAKE_CHILD_PID="$T/child.pid" \
        "$SCRIPT" --output "$OUT_DIR" --devices iphone --languages en,de > /dev/null 2>&1 < /dev/null &
    killed=$!
    read -t 60 -u 7 started   # the test of the language has started
    kill -9 "$killed"; { wait "$killed"; } 2>/dev/null
    kill "$(cat "$T/child.pid" 2>/dev/null)" 2>/dev/null
    exec 7>&-
    rm -rf "$LOCK"
    OUT="the run was killed while it captured $language"
    expect "$name: no capture of the earlier run is left" "the captures are: en $(captures iphone en), de $(captures iphone de)" \
        no_old_capture
    expect "  leaves no half-made set" "a .partial is left" no_partial
}
killed_in "a run killed during its first language" en
expect "  leaves no capture of that language" "the captures are: $(captures iphone en)" [ -z "$(captures iphone en)" ]
expect "  leaves none of the language after it" "the captures are: $(captures iphone de)" [ -z "$(captures iphone de)" ]
run -- --compose-only --languages en,de
expect "  and a --compose-only after it" "exit $RC, want a failure" [ "$RC" != 0 ]
expect "    does not compose" "the composer ran" not_composed
killed_in "a run killed during its second language" de
expect "  keeps the first language, as that run took it" "the captures are: $(captures iphone en)" [ "$(captures iphone en)" = "$six" ]
expect "  they are not those of the earlier run" "$(cat "$OUT_DIR/captures/iphone/en/01.png")" grep -q "png of en-01.png" "$OUT_DIR/captures/iphone/en/01.png"
expect "  leaves no capture of the language it was in" "the captures are: $(captures iphone de)" [ -z "$(captures iphone de)" ]
run -- --compose-only --languages en,de
expect "  a --compose-only for both languages after it" "exit $RC, want a failure" [ "$RC" != 0 ]
expect "    names a missing capture of the second" "no mention of iphone/de/01.png" says "iphone/de/01.png"
expect "    does not compose" "the composer ran" not_composed
run -- --compose-only --languages en
expect "  a --compose-only for the language that is whole" "exit $RC" [ "$RC" = 0 ]
expect "    composes it" "the composer did not run" composed

# 14. The plan is checked before anything is built: a run whose StoreScreenshots plan does not run the screenshot test of a
#     language asked for, in the new app's UI-test target, is refused at once and names what is missing, instead of failing
#     after the build. The plan of the repository has every language. The refusals are made on a copy of the tool in a fake
#     repository, whose plan is the one of the repository changed one way at a time.
every="en,de,es,es-ES,fr,it,pt,pt-PT"
rm -rf "$LOCK" "$OUT_DIR"; run -- --languages "$every"
expect "the plan of the repository, for every language" "exit $RC: $OUT" [ "$RC" = 0 ]
# Each language is captured in the language and region of its people, on the simulator and so in the system's screens
set_to() {
    called "simctl spawn OWN-UDID defaults write -g AppleLanguages -array $1" \
        && called "simctl spawn OWN-UDID defaults write -g AppleLocale $2"
}
for pair in en:en_US de:de_DE es-MX:es_MX es-ES:es_ES fr:fr_FR it:it_IT pt-BR:pt_BR pt-PT:pt_PT; do
    expect "  sets the simulator to ${pair%%:*} in ${pair##*:}" "no such language and region" set_to "${pair%%:*}" "${pair##*:}"
done
for language in ${every//,/ }; do
    expect "  keeps the six captures of $language in a folder of their own" "the captures are: $(captures iphone "$language")" \
        [ "$(captures iphone "$language")" = "$six" ]
done
# handed <language> <the way to answer questions> <the way to send the PDF>: the texts the language's test was handed
handed() { grep -qxF "$1|$2|$3" "$FAKE_TEXTS"; }
handed_what="the tests were handed: $(cat "$FAKE_TEXTS")"
expect "  hands the test of es the texts of Latin America" "$handed_what" \
    handed es "Responder unas preguntas" "Enviar o guardar PDF"
expect "  hands the test of es-ES those of Spain" "$handed_what" \
    handed es-ES "Responder a unas preguntas" "Enviar o guardar PDF"
expect "  hands the test of pt the texts of Brazil" "$handed_what" \
    handed pt "Responder a algumas perguntas" "Enviar ou salvar PDF"
expect "  hands the test of pt-PT those of Portugal" "$handed_what" \
    handed pt-PT "Responder a algumas perguntas" "Enviar ou guardar PDF"
expect "  gives the composer every language" "the composer ran with: $(cat "$COMPOSED")" grep -qF " iphone $every" "$COMPOSED"
# With no --languages the tool takes every language it knows
rm -rf "$LOCK"; : > "$COMPOSED"
OUT="$("$SCRIPT" --output "$OUT_DIR" --devices iphone --compose-only 2>&1 < /dev/null)"; RC=$?
expect "no --languages" "exit $RC" [ "$RC" = 0 ]
expect "  takes every language" "the composer ran with: $(cat "$COMPOSED")" grep -qF " iphone $every" "$COMPOSED"
# The captures of a variety are its own: those of the language beside them do not stand in for them
rm -rf "$LOCK" "$OUT_DIR"; put_captures iphone es 6
run -- --compose-only --languages es,es-ES
expect "es-ES without captures of its own" "exit $RC, want a failure" [ "$RC" != 0 ]
expect "  names the missing capture" "no mention of iphone/es-ES/01.png" says "iphone/es-ES/01.png"
expect "  does not compose" "the composer ran" not_composed
# The composer takes the captures of those varieties for their locales: its list and the tool's are the same
tool_varieties() { sed -n 's/^.*LANGUAGE_CODES="\([^"]*\)".*$/\1/p' "$SCRIPT" | tr ' ' '\n' | grep -e - | sort; }
composer_varieties() { sed -n '/^let varietiesWithCaptures/s/[^"]*"\([^"]*\)"[^"]*/\1 /gp' "$COMPOSER" | tr ' ' '\n' | grep . | sort; }
same_varieties() { [ -n "$(tool_varieties)" ] && [ "$(tool_varieties)" = "$(composer_varieties)" ]; }
expect "the varieties with captures of their own" \
    "the tool has: $(tool_varieties | tr '\n' ' '); the composer: $(composer_varieties | tr '\n' ' ')" same_varieties
REPO="$T/repo"; REAL_SCRIPT="$SCRIPT"
PLAN_COPY="$REPO/TestPlans/StoreScreenshots.xctestplan"
mkdir -p "$REPO/Tools/Release" "$REPO/TestPlans" "$REPO/PrestoCVNext/Resources" "$REPO/docs/release"
# The tool sources the simulator steps it shares with the screen walk from its own folder
cp "$SCRIPT" "$COMPOSER" "$HERE/simulator.sh" "$REPO/Tools/Release/"
cp "$HERE/../../PrestoCVNext/Resources/Localizable.xcstrings" "$REPO/PrestoCVNext/Resources/"
cp "$HERE/../../docs/release/store-listing.md" "$REPO/docs/release/"
SCRIPT="$REPO/Tools/Release/store-screenshots.sh"
# fake_repo [<python statement on the plan p and its UI-test target t>]: the plan and the test of the repository, the plan
# changed by the statement
fake_repo() {
    python3 -I - "$HERE/../../TestPlans/StoreScreenshots.xctestplan" "$PLAN_COPY" "${1:-pass}" <<'PY'
import json, sys
p = json.load(open(sys.argv[1], encoding="utf-8"))
t = p["testTargets"][0]
exec(sys.argv[3])
json.dump(p, open(sys.argv[2], "w", encoding="utf-8"), indent=2)
PY
}
fake_repo; rm -rf "$LOCK"; run -- --languages en,de
expect "the fake repository as it is" "exit $RC: $OUT" [ "$RC" = 0 ]
rm -f "$PLAN_COPY"
check_refused "no StoreScreenshots plan" "no test plan TestPlans/StoreScreenshots.xctestplan"
echo '{ "testTargets" : [' > "$PLAN_COPY"
check_refused "a plan that is not JSON" "TestPlans/StoreScreenshots.xctestplan is not a test plan"
fake_repo 'p["testTargets"] = {}'
check_refused "a plan whose targets are not a list" "TestPlans/StoreScreenshots.xctestplan is not a test plan"
fake_repo 't["target"]["name"] = "PrestoCVUITests"'
check_refused "a plan without the new app's UI-test target" "the StoreScreenshots plan does not run the target PrestoCVNextUITests"
fake_repo 't["enabled"] = False'
check_refused "a plan whose UI-test target is off" "the StoreScreenshots plan does not run the target PrestoCVNextUITests"
fake_repo 't["selectedTests"] = ["LaunchSeedUITests"]'
check_refused "a plan that selects another test" "the StoreScreenshots plan does not run StoreScreenshotsUITests/testEnglish()"
fake_repo 't["skippedTests"] = t.pop("selectedTests")'
check_refused "a plan that skips the screenshot test" "the StoreScreenshots plan does not run StoreScreenshotsUITests/testEnglish()"
fake_repo 'del t["selectedTests"]; t["skippedTests"] = ["StoreScreenshotsUITests/testGerman()"]'
check_refused "a plan that skips the test of a language asked for" \
    "the StoreScreenshots plan does not run StoreScreenshotsUITests/testGerman()" --languages en,de
fake_repo 't["selectedTests"] = ["StoreScreenshotsUITests/testEnglish()"]'
check_refused "a plan that selects only the test of another language" \
    "the StoreScreenshots plan does not run StoreScreenshotsUITests/testGerman()" --languages en,de
rm -rf "$LOCK"; run -- --languages en
expect "  is enough for that language" "exit $RC: $OUT" [ "$RC" = 0 ]
# A run that only composes builds nothing, so it needs no plan
rm -f "$PLAN_COPY"; rm -rf "$LOCK" "$OUT_DIR"; put_captures iphone en 6
run -- --compose-only
expect "a --compose-only run without a plan" "exit $RC: $OUT" [ "$RC" = 0 ]
expect "  composes" "the composer did not run" composed
SCRIPT="$REAL_SCRIPT"

# 15. After the build, Xcode is asked which tests the plan runs, and a run whose list lacks the test of a language asked for
#     is refused before any capture, naming the missing tests: the plan and the target can say they run a test that the
#     build does not hold, and only Xcode knows what it builds. The enumeration is made with what the build was made with.
enumerated() { grep -qF -- "-enumerate-tests" "$XB_LOG"; }
no_capture() { ! grep -qF -- "-only-testing" "$XB_LOG" && not_called "simctl erase" && not_called "simctl boot"; }
# The enumeration is the build's call with the verb test-without-building, the destination, and the enumeration's own options
same_as_the_build() {
    local build enumeration
    build="$(sed -n 's/^xcodebuild build-for-testing //p' "$XB_LOG")"
    enumeration="$(grep -F -- "-enumerate-tests" "$XB_LOG")"
    [ -n "$build" ] && [[ "$enumeration" == "xcodebuild test-without-building $build "* ]] &&
        [[ "$enumeration" == *"-destination id=OWN-UDID"* ]] && [[ "$enumeration" == *"-scheme PrestoCV"* ]] &&
        [[ "$enumeration" == *"-testPlan StoreScreenshots"* ]] && [[ "$enumeration" == *"-derivedDataPath $TMPDIR/prestocv-store-screenshots/DerivedData"* ]]
}
asked_after_the_build() {
    awk '/^xcodebuild build-for-testing /{b=NR} /-enumerate-tests/{e=NR} /-only-testing/{if(!t)t=NR}
        END{exit !(b && e > b && t > e)}' "$XB_LOG"
}
check_enumeration_refused() {
    local name="$1" message="$2"; shift 2
    rm -rf "$LOCK"; run "$@" -- --languages en,de
    expect "$name" "exit $RC, want 2" [ "$RC" = 2 ]
    expect "  says why" "no mention of $message" says "$message"
    expect "  captures nothing" "a capture was started: $(cat "$XB_LOG")" no_capture
    expect "  composes nothing" "the composer ran" not_composed
    expect "  puts the simulator back" "the last calls are not the clearing of the status bar and the shutdown" put_back OWN-UDID
    expect "  leaves no lock" "$LOCK is left" no_lock
}
rm -rf "$LOCK" "$OUT_DIR"; run -- --languages en,de
expect "a list of tests with the test of every language asked for" "exit $RC: $OUT" [ "$RC" = 0 ]
expect "  was asked for, once" "the enumeration ran $(grep -cF -- -enumerate-tests "$XB_LOG") times" [ "$(grep -cF -- -enumerate-tests "$XB_LOG")" = 1 ]
expect "  with the scheme, plan, derived data and destination of the build" "the calls are: $(cat "$XB_LOG")" same_as_the_build
expect "  after the build and before the first capture" "the calls are: $(cat "$XB_LOG")" asked_after_the_build
expect "  into the device's work folder" "no tests.json in the output path" \
    grep -qF -- "-test-enumeration-output-path $TMPDIR/prestocv-store-screenshots/iphone-tests.json" "$XB_LOG"
expect "  as flat JSON" "no flat JSON" grep -qF -- "-test-enumeration-format json -test-enumeration-style flat" "$XB_LOG"
expect "  composes" "the composer did not run" composed
check_enumeration_refused "a list without the test of a language asked for" \
    "PrestoCVNextUITests/StoreScreenshotsUITests/testGerman()" FAKE_ENUM_MISSING=German
expect "  asked Xcode" "no enumeration" enumerated
check_enumeration_refused "a list without the tests of two languages" "testEnglish()" FAKE_ENUM_MISSING=English,German
expect "  names the second too" "no mention of testGerman()" says "testGerman()"
rm -rf "$LOCK"; run FAKE_ENUM_MISSING=German -- --languages en
expect "a list without the test of a language that was not asked for" "exit $RC: $OUT" [ "$RC" = 0 ]
check_enumeration_refused "an enumeration that reports an error" "enumeration" FAKE_ENUM=errors
check_enumeration_refused "a list with no value for the plan" "StoreScreenshots" FAKE_ENUM=noplan
check_enumeration_refused "an enumeration that fails" "enumerat" FAKE_ENUM=fail
# A list of another shape is refused, never read as a list without errors: Xcode's format may change
check_enumeration_refused "a list whose errors are null" "not a list that can be read" FAKE_ENUM=nullerrors
check_enumeration_refused "a list whose errors are an object" "not a list that can be read" FAKE_ENUM=objecterrors
check_enumeration_refused "a list of bare test names" "not a list that can be read" FAKE_ENUM=plainnames

# The test sets a time allowance for each language, and Xcode enforces it only where the plan turns test timeouts on
PLAN="$HERE/../../TestPlans/StoreScreenshots.xctestplan"
expect "the StoreScreenshots plan" "does not turn test timeouts on, so a test that hangs is never ended" grep -q '"testTimeoutsEnabled" : true' "$PLAN"

# The composer writes the iPad's date again in the language of each locale, and refuses a language it has no date for: every
# language of the listing has one, and so has each variety with captures of its own
LISTING="$HERE/../../docs/release/store-listing.md"
listed_languages() {
    { sed -n 's/^## .*, \([a-z][a-z]\)\(-[A-Z][A-Z]\)\{0,1\}$/\1/p' "$LISTING"; tool_varieties; } | sort -u
}
dated_languages() { sed -n '/^let statusBarDates/,/^]/s/^    "\([a-zA-Z-]*\)": ".*",$/\1/p' "$COMPOSER" | sort -u; }
undated() { comm -23 <(listed_languages) <(dated_languages); }
all_dated() { [ -n "$(listed_languages)" ] && [ -z "$(undated)" ]; }
expect "the languages of the listing" "the composer has no status bar date for: $(undated | tr '\n' ' ')" all_dated
# The dates are of the day the clock is set to: each names its day of the month, and the English one, in the device's
# format (EEE MMM d), is that day's
date_of() { sed -n "/^let statusBarDates/,/^]/s/^    \"$1\": \"\(.*\)\",\$/\1/p" "$COMPOSER"; }
english_day() {
    LC_ALL=C python3 -I -c 'import datetime, sys; day = datetime.date.fromisoformat(sys.argv[1])
print(day.strftime("%a %b ") + str(day.day))' "$DAY"
}
without_the_day() {
    local language
    [ -n "$DAY" ] || return 0
    for language in $(dated_languages); do
        [[ " $(date_of "$language" | tr -d .) " == *" $((10#${DAY##*-})) "* ]] || echo "$language"
    done
}
days_named() { [ -n "$DAY" ] && [ -n "$(dated_languages)" ] && [ -z "$(without_the_day)" ]; }
expect "  each names the day of the month of ${DAY:-?}" "these do not: $(without_the_day | tr '\n' ' ')" days_named
expect "  the English one is that day" "the English date is \"$(date_of en)\", ${DAY:-?} is \"$(english_day)\"" \
    [ "$(date_of en)" = "$(english_day)" ]

echo "store-screenshots-selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]
