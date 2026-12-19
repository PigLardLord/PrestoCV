#!/usr/bin/env bash
# Self-test of the screen walk's runner (walk.sh) and watcher (watcher.sh). It runs them with stand-ins for xcrun,
# xcodebuild, mktemp, df and plutil, put first on the PATH: they record what they are asked, keep a list of simulators,
# "shoot" by writing the simulator's appearance into the picture's file, and play the walk's test (each test method is
# one stop, which writes its ready- file and waits for its done- file as the real test does). So it runs on Linux, in
# Tools/check-linux.sh, and touches no simulator. It checks that:
#   - the watcher answers a stop in this order: the status bar (9:41 on the walk's day), light, a picture, dark, a picture,
#     light, then the done- file; refuses a ready- file that names a simulator it was not given, that is a link, or whose
#     name is not a plain file name, and a stop whose done- file is a link; exits 1 when a status bar fails or at its
#     deadline, and 0 on finished; stops a simctl call that does not end, and then answers every stop at once without
#     shooting it;
#   - the runner checks its arguments, the pieces against the test methods and this Mac (Xcode, the runtime, the device
#     types, the free disk) before it erases anything, each with its own message; erases, boots, builds once and tests,
#     in that order, only the simulators of its reserved name, made when they are missing; runs every method once at each
#     text size on both devices; names a failed piece and exits 1, and keeps the earlier try of a piece it runs again;
#     does not run a piece whose --before-piece command fails; refuses a shared folder that is a link or that existed,
#     and a link in it;
#     and on a signal stops the tests, ends the watchers and removes the shared folder, even when a second signal comes
#     during that cleanup.
#
#   Tools/ScreenWalk/selftest.sh
#
# The test methods are those of PrestoCVNextUITests/ScreenWalkUITests.swift, or of the file SCREEN_WALK_SWIFT names.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
WALK="$HERE/walk.sh"
WATCHER="$HERE/watcher.sh"
SWIFT="${SCREEN_WALK_SWIFT:-$ROOT/PrestoCVNextUITests/ScreenWalkUITests.swift}"
REAL_MKTEMP="$(command -v mktemp)"
T="$("$REAL_MKTEMP" -d "${TMPDIR:-/tmp}/screen-walk-selftest.XXXXXX")" || { echo "screen-walk selftest: no temporary folder"; exit 1; }
# The path as the runner writes it (cd && pwd): on a Mac TMPDIR ends with a slash, and the stand-ins compare paths as text
T="$(cd "$T" && pwd)" || { echo "screen-walk selftest: no temporary folder"; exit 1; }
LIVE=""
cleanup() {
    local pid
    for pid in $LIVE; do kill -KILL "$pid" 2>/dev/null; done
    rm -rf "$T"
}
trap cleanup EXIT
pass=0; fail=0

BIN="$T/bin"; STATE="$T/state"; LOG="$T/calls.log"; SIMS="$T/simulators"
mkdir -p "$BIN" "$STATE" "$T/user"
export PATH="$BIN:$PATH" HOME="$T/user" FAKE_LOG="$LOG" FAKE_SIMS="$SIMS" FAKE_STATE="$STATE" FAKE_SWIFT="$SWIFT"
export FAKE_ROOT="$ROOT" REAL_MKTEMP SCREEN_WALK_SWIFT="$SWIFT" SCREEN_WALK_TEST_NO_PAUSE=1

# MARK: - The stand-ins

# xcrun simctl: the simulators are the lines "<udid>|<name>|<runtime>" of FAKE_SIMS. A call made while the folder
# FAKE_WATCH holds a done- file is marked so in the log.
cat > "$BIN/xcrun" <<'FAKE'
#!/usr/bin/env bash
if [ -n "${FAKE_WATCH:-}" ] && ls "$FAKE_WATCH"/done-* > /dev/null 2>&1; then
    echo "xcrun $* (with a done- file)" >> "$FAKE_LOG"
else
    echo "xcrun $*" >> "$FAKE_LOG"
fi
[ "$1" = simctl ] || { echo "stand-in xcrun: only simctl, not: $*" >&2; exit 64; }
shift
case "$1" in
    list)
        case "$2 ${3:-}" in
            "runtimes available")
                echo "== Runtimes =="
                echo "iOS 26.5 (26.5 - 23F77) - com.apple.CoreSimulator.SimRuntime.iOS-26-5"
                echo "iOS 27.0 (27.0 - 24A335) - com.apple.CoreSimulator.SimRuntime.iOS-27-0" ;;
            "devicetypes ")
                echo "== Device Types =="
                echo "iPhone 17 Pro (com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro)"
                echo "iPhone 17 Pro Max (com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max)"
                echo "iPad Pro 13-inch (M5) (com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-8GB)" ;;
            "devices available")
                echo "== Devices =="
                echo "-- iOS 26.5 --"
                while IFS='|' read -r udid name runtime; do echo "    $name ($udid) (Shutdown) "; done < "$FAKE_SIMS" ;;
            *) echo "stand-in xcrun: no such list: $*" >&2; exit 64 ;;
        esac ;;
    create)
        udid="$(printf 'CCCCCCCC-0000-4000-8000-%012d' "$(wc -l < "$FAKE_SIMS")")"
        echo "$udid|$2|$4" >> "$FAKE_SIMS"
        echo "$udid" ;;
    erase) [ "${FAKE_FAIL_ERASE:-}" != "$2" ] || { echo "stand-in: the erase failed" >&2; exit 1; } ;;
    spawn) case "$*" in *" defaults read com.apple.keyboard.preferences DidShowContinuousPathIntroduction") echo 1 ;; esac ;;
    ui) echo "$4" > "$FAKE_STATE/appearance-$2" ;;
    io)
        # FAKE_HANG_SCREENSHOT=1: a simulator that no longer answers; the call never ends, and leaves its pid
        if [ "${FAKE_HANG_SCREENSHOT:-}" = 1 ]; then echo $$ > "$FAKE_STATE/hung-screenshot"; exec sleep 600; fi
        # FAKE_PLANT_DONE=<target>: while the light picture of a stop is taken, a link done-<stop> to <target> appears
        if [ -n "${FAKE_PLANT_DONE:-}" ]; then
            case "$4" in *-light.png) stop="${4##*/}"; ln -s "$FAKE_PLANT_DONE" "$FAKE_WATCH/done-${stop%-light.png}" ;; esac
        fi
        echo "picture of $2 in $(cat "$FAKE_STATE/appearance-$2" 2>/dev/null || echo none)" > "$4" ;;
    status_bar) [ "${FAKE_FAIL_STATUS_BAR:-}" != 1 ] || { echo "stand-in: status_bar failed" >&2; exit 1; } ;;
    shutdown)
        # FAKE_HANG_SHUTDOWN=1: a simulator that no longer shuts down once its tests have run (in the walk's cleanup);
        # the call never ends, and leaves its pid
        if [ "${FAKE_HANG_SHUTDOWN:-}" = 1 ] && grep -q 'xcodebuild test-without-building' "$FAKE_LOG"; then
            echo $$ >> "$FAKE_STATE/hung-shutdown"; exec sleep 600
        fi ;;
    boot|bootstatus) ;;
    *) echo "stand-in xcrun: unknown simctl $1" >&2; exit 64 ;;
esac
exit 0
FAKE

# xcodebuild: the build, and the walk's test, one stop per test method, as the test stops (see the header)
cat > "$BIN/xcodebuild" <<'FAKE'
#!/usr/bin/env bash
echo "xcodebuild $*" >> "$FAKE_LOG"
if [ "$*" = -version ]; then
    [ "${FAKE_NO_XCODE:-}" != 1 ] || { echo "xcode-select: error: no Xcode" >&2; exit 1; }
    echo "Xcode 27.2"; exit 0
fi
for wanted in "-project $FAKE_ROOT/PrestoCV.xcodeproj" "-scheme PrestoCV" "-testPlan ScreenWalk" "-derivedDataPath "; do
    case " $* " in *" $wanted"*) ;; *) echo "stand-in xcodebuild: no '$wanted' in: $*" >&2; exit 4 ;; esac
done
case " $* " in
    # FAKE_BUILD_SECONDS=<n>: a build that takes n seconds, as on a loaded machine
    *" build-for-testing "*) [ "${FAKE_FAIL_BUILD:-}" != 1 ] || { echo "error: the build failed" >&2; exit 65; }
        sleep "${FAKE_BUILD_SECONDS:-0}"; exit 0 ;;
    *" test-without-building "*) ;;
    *) echo "stand-in xcodebuild: no action in: $*" >&2; exit 4 ;;
esac
case " $* " in *" -parallel-testing-enabled NO "*) ;; *) echo "stand-in xcodebuild: parallel testing is on" >&2; exit 4 ;; esac
udid=""; methods=""
for argument in "$@"; do
    case "$argument" in
        id=*) udid="${argument#id=}" ;;
        -only-testing:PrestoCVNextUITests/ScreenWalkUITests) methods="$methods ALL" ;;
        -only-testing:PrestoCVNextUITests/ScreenWalkUITests/*) methods="$methods ${argument##*/}" ;;
        -only-testing:*) echo "stand-in xcodebuild: no such test: $argument" >&2; exit 4 ;;
    esac
done
size="${TEST_RUNNER_SCREEN_WALK_TEXT_SIZE:-}"; dir="${TEST_RUNNER_SCREEN_WALK_DIR:-}"
case "$size" in usual) suffix="" ;; large) suffix="-ax" ;; *) echo "stand-in test: no text size" >&2; exit 4 ;; esac
[ -n "$dir" ] || { echo "stand-in test: no SCREEN_WALK_DIR" >&2; exit 4; }
case "$(grep "^$udid|" "$FAKE_SIMS" | cut -d'|' -f2)" in *iPad*) device=ipad ;; *) device=iphone ;; esac
echo "test $udid $size $dir$methods" >> "$FAKE_LOG"
echo "mode $dir $(ls -ld "$dir" | cut -c1-10)" >> "$FAKE_LOG"
[ "$methods" != " ALL" ] || methods="$(grep -o 'func test[A-Za-z0-9_]*' "$FAKE_SWIFT" | sed 's/^func //')"
status=0
for method in $methods; do
    stop="$method$suffix"; full="$stop-$device"
    rm -f "$dir/$device/done-$full"
    echo "$stop" >> "$dir/$device/stops-$device.txt"
    # The ready- file appears whole, as the walk's test writes it (atomically): under a name the watcher does not read,
    # then renamed
    printf '%s' "$udid" > "$dir/$device/writing-$full" && mv "$dir/$device/writing-$full" "$dir/$device/ready-$full"
    for tries in $(seq 1 400); do [ ! -e "$dir/$device/done-$full" ] || break; sleep 0.05; done
    if [ -e "$dir/$device/done-$full" ]; then echo "test saw done-$full" >> "$FAKE_LOG"; else echo "no answer for $full"; status=65; fi
    case " ${FAKE_FAIL_METHODS:-} " in *" $method "*) echo "$method failed"; status=65 ;; esac
    # A test that hangs leaves its pid in hanging-<device>, written whole (under another name, then renamed): a reader
    # that sees the file sees the pid
    if [ "${FAKE_HANG:-}" = 1 ]; then
        echo $$ > "$FAKE_STATE/writing-$device" && mv "$FAKE_STATE/writing-$device" "$FAKE_STATE/hanging-$device"
        sleep 60
    fi
    # A test that ignores TERM, and says so: the runner has to KILL it, 2 s later. It leaves its process group.
    if [ "${FAKE_HANG:-}" = stubborn ]; then
        trap 'echo "stand-in test ignored TERM" >> "$FAKE_LOG"' TERM
        ps -o pgid= -p $$ | tr -d ' ' > "$FAKE_STATE/writing-$device" \
            && mv "$FAKE_STATE/writing-$device" "$FAKE_STATE/hanging-$device"
        while :; do sleep 0.1; done
    fi
done
# FAKE_PLANT_LINKS=1: the test leaves links where the runner writes and reads: finished, to a file, and its stops- file,
# to another file
if [ "${FAKE_PLANT_LINKS:-}" = 1 ]; then
    ln -sfn "$FAKE_STATE/victim" "$dir/$device/finished"
    rm -f "$dir/$device/stops-$device.txt"; ln -s "$FAKE_STATE/secret" "$dir/$device/stops-$device.txt"
fi
exit "$status"
FAKE

# mktemp: only the walk's shared folder, made in the state folder, open to every user so that the walk has to close it;
# FAKE_SHARED=existing or link hands back a folder that already holds a file, or a link to a folder
cat > "$BIN/mktemp" <<'FAKE'
#!/usr/bin/env bash
echo "mktemp $*" >> "$FAKE_LOG"
[ "$*" = "-d /tmp/prestocv-screen-walk.XXXXXX" ] || { echo "stand-in mktemp: not the walk's template: $*" >&2; exit 1; }
case "${FAKE_SHARED:-}" in
    existing) mkdir -p "$FAKE_STATE/existing"; : > "$FAKE_STATE/existing/planted"; echo "$FAKE_STATE/existing" ;;
    link) mkdir -p "$FAKE_STATE/elsewhere"; ln -sfn "$FAKE_STATE/elsewhere" "$FAKE_STATE/link"; echo "$FAKE_STATE/link" ;;
    *) made="$("$REAL_MKTEMP" -d "$FAKE_STATE/prestocv-screen-walk.XXXXXX")" && chmod 777 "$made" && echo "$made" ;;
esac
FAKE

# df -Pk <folder>: 100 GB free, or none in the folder FAKE_LOW names
cat > "$BIN/df" <<'FAKE'
#!/usr/bin/env bash
free=104857600; [ "${2:-}" != "${FAKE_LOW:-}" ] || free=0
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
echo "/dev/stand-in 209715200 104857600 $free 50% /"
FAKE

# plutil: the first boot's migration has always reached the disk
printf '#!/usr/bin/env bash\nexit 0\n' > "$BIN/plutil"
chmod +x "$BIN/xcrun" "$BIN/xcodebuild" "$BIN/mktemp" "$BIN/df" "$BIN/plutil"

# MARK: - Helpers

IPHONE="11111111-1111-4111-8111-111111111111"
# Another runtime's walk simulator, and someone else's: the walk never touches them
OTHER_RUNTIME="33333333-3333-4333-8333-333333333333"
THEIRS="44444444-4444-4444-8444-444444444444"
IPAD_NAME="PrestoCV walk iPad Pro 13-inch (M5) (iOS 26.5)"
# The simulators of the stand-in Mac: the walk's iPhone is there, its iPad is not yet
reset_simulators() {
    printf '%s\n' "$IPHONE|PrestoCV walk iPhone 17 Pro (iOS 26.5)|com.apple.CoreSimulator.SimRuntime.iOS-26-5" \
        "$OTHER_RUNTIME|PrestoCV walk iPhone 17 Pro (iOS 27.0)|com.apple.CoreSimulator.SimRuntime.iOS-27-0" \
        "$THEIRS|My iPhone 17 Pro|com.apple.CoreSimulator.SimRuntime.iOS-26-5" > "$SIMS"
}
ipad() { grep "|$IPAD_NAME|" "$SIMS" | cut -d'|' -f1; }

# expect <name> <what failed> <test command...>
expect() {
    local name="$1" what="$2"; shift 2
    if "$@"; then pass=$((pass + 1)); echo "ok   $name"; return; fi
    fail=$((fail + 1)); echo "FAIL $name: $what"; sed 's/^/     /' <<< "${OUT:-}" | tail -n 15
}

# walk <environment assignments>... -- <arguments>...: runs walk.sh; OUT, RC, and LOG holds the calls
walk() {
    local env=()
    while [ "$1" != -- ]; do env+=("$1"); shift; done; shift
    : > "$LOG"
    OUT="$(env ${env[@]+"${env[@]}"} "$WALK" "$@" 2>&1 < /dev/null)"; RC=$?
}
says() { grep -qF -- "$1" <<< "$OUT"; }
called() { grep -qxF -- "$1" "$LOG"; }
count() { grep -cF -- "$1" "$LOG"; }
# No simulator was erased, made or booted, and no test or build ran
nothing_done() { ! grep -qE "^xcrun simctl (erase|create|boot)|^xcodebuild (build|test)" "$LOG"; }
# The calls of xcrun and xcodebuild that name a simulator, other than listing them
touched() { grep -E "^xcrun simctl [a-z_]+ |^xcodebuild " "$LOG" | grep -v "^xcrun simctl list" | grep -F -- "$1"; }
# The first line of LOG that holds a text
line_of() { grep -nF -- "$1" "$LOG" | head -n 1 | cut -d: -f1; }
# "<device> <size> <method>" for each test a run gave the stand-in test, sorted
tests_run() {
    local udid size dir methods method
    grep '^test ' "$LOG" | while read -r _ udid size dir methods; do
        for method in $methods; do
            if [ "$udid" = "$IPHONE" ]; then echo "iphone $size $method"; else echo "ipad $size $method"; fi
        done
    done | sort
}
# while_walking <pid> <command...>: runs the command every 0.05 s until it succeeds (0), or until the walk <pid> has
# ended or 120 s have gone by (1). The 120 s only guard against a hang: on a loaded machine the walk can take many times
# as long to reach a step as when the machine is idle (over 10 s to its tests during a Linux check), so a case waits for
# its step, however long that takes, and fails on its own line when the step never comes.
while_walking() {
    local pid="$1" began=$SECONDS; shift
    while [ $((SECONDS - began)) -lt 120 ]; do
        if "$@"; then return 0; fi
        if ! kill -0 "$pid" 2>/dev/null; then "$@"; return; fi
        sleep 0.05
    done
    return 1
}
# Both stand-in tests hang (FAKE_HANG), each having written its hanging- file
both_tests_hang() { [ -e "$STATE/hanging-iphone" ] && [ -e "$STATE/hanging-ipad" ]; }
# The walk's cleanup has begun: a stand-in test that ignores TERM got it
cleanup_began() { grep -q "stand-in test ignored TERM" "$LOG"; }
# walk_ended <pid>: the walk has ended
walk_ended() { ! kill -0 "$1" 2>/dev/null; }

# The pieces, as walk.sh lists them, and the test methods
eval "$(sed -n '/^PIECES=(/,/^)/p' "$WALK")"
PIECE_COUNT=${#PIECES[@]}
METHODS="$(grep -o 'func test[A-Za-z0-9_]*' "$SWIFT" 2>/dev/null | sed 's/^func //' | sort)"
METHOD_COUNT="$(echo "$METHODS" | grep -c .)"
# first_method <nn>: the first method of a piece, without its text size
first_method() { local words; words=(${PIECES[$((10#$1 - 1))]}); echo "${words[0]%%:*}"; }
if [ "$METHOD_COUNT" = 0 ] || [ "$PIECE_COUNT" = 0 ]; then
    echo "screen-walk selftest: no test methods in $SWIFT, or no pieces in $WALK"; exit 1
fi

# MARK: - The watcher

# watch <udid> <environment...>: starts a watcher of $T/watch for that simulator, into $T/watched; its pid in WATCHING
watch() {
    local udid="$1"; shift
    rm -rf "$T/watch" "$T/watched"; mkdir -p "$T/watch"; : > "$LOG"
    env FAKE_WATCH="$T/watch" "$@" "$WATCHER" --watch "$T/watch" --output "$T/watched" --udid "$udid" --deadline 30 \
        > "$T/watcher.log" 2>&1 &
    WATCHING=$!; LIVE="$LIVE $WATCHING"
}
# stop_watching: writes finished and waits for the watcher; WRC is its exit status, OUT its log
stop_watching() {
    : > "$T/watch/finished"
    WRC=0; wait "$WATCHING" || WRC=$?
    OUT="$(cat "$T/watcher.log")"
}
# ready <name> <udid>: the ready- file of a stop, holding <udid>, written whole as the walk's test writes it: under a
# name the watcher does not read, then renamed
ready() { printf '%s' "$2" > "$T/watch/writing-$1" && mv "$T/watch/writing-$1" "$T/watch/ready-$1"; }
# answered <name> [<tries>]: waits for the done- file of a stop, <tries> times 0.05 s (10 s by default)
answered() {
    local tries
    for tries in $(seq 1 "${2:-200}"); do [ ! -e "$T/watch/done-$1" ] || return 0; sleep 0.05; done
    return 1
}

# 1. A stop: the status bar, light, a picture, dark, a picture, light, and then the done- file
watch "$IPHONE"
ready 01a-start-iphone "$IPHONE"
answered 01a-start-iphone && echo "done- appeared" >> "$LOG"
stop_watching
order="$(grep -E "^xcrun simctl (status_bar|ui|io) |^done- appeared" "$LOG" | sed -E 's/ --time [^ ]+ .*/ (time)/')"
want="$(printf '%s\n' "xcrun simctl status_bar $IPHONE override (time)" "xcrun simctl ui $IPHONE appearance light" \
    "xcrun simctl io $IPHONE screenshot $T/watched/png/01a-start-iphone-light.png" "xcrun simctl ui $IPHONE appearance dark" \
    "xcrun simctl io $IPHONE screenshot $T/watched/png/01a-start-iphone-dark.png" "xcrun simctl ui $IPHONE appearance light" \
    "done- appeared")"
expect "the watcher answers a stop" "exit $WRC" [ "$WRC" = 0 ]
expect "  in the order: status bar, light, picture, dark, picture, light, done-" "the steps were: $order" [ "$order" = "$want" ]
expect "  sets the clock to 9:41 on the walk's day, with fractional seconds and an offset" "no such status bar" \
    grep -qE "^xcrun simctl status_bar $IPHONE override --time 2026-12-10T09:41:00\.000[+-][0-9]{2}:[0-9]{2} " "$LOG"
expect "  with full battery, full Wi-Fi and signal, and no carrier name" "$(grep 'status_bar' "$LOG")" \
    grep -qE " --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 \
--operatorName  --batteryState charged --batteryLevel 100$" "$LOG"
expect "  takes the light picture in light" "$(cat "$T/watched/png/01a-start-iphone-light.png" 2>&1)" \
    grep -qx "picture of $IPHONE in light" "$T/watched/png/01a-start-iphone-light.png"
expect "  and the dark one in dark" "$(cat "$T/watched/png/01a-start-iphone-dark.png" 2>&1)" \
    grep -qx "picture of $IPHONE in dark" "$T/watched/png/01a-start-iphone-dark.png"
expect "  ends on finished" "no finished line" says "finished after 1 stops, 0 problems"

# 2. A ready- file that names a simulator the watcher was not given: refused once, never answered, exit 1
watch "$IPHONE"
ready 02a-list-iphone "$THEIRS"
sleep 1
stop_watching
expect "a ready- file naming another simulator" "exit $WRC, want 1" [ "$WRC" = 1 ]
expect "  is never answered" "a done- file was written" [ ! -e "$T/watch/done-02a-list-iphone" ]
expect "  leaves that simulator alone" "$(touched "$THEIRS")" [ -z "$(touched "$THEIRS")" ]
expect "  takes no picture" "$(ls "$T/watched/png")" [ -z "$(ls "$T/watched/png")" ]
expect "  is said once" "$(grep -c refused <<< "$OUT") lines" [ "$(grep -c 'refused ready-02a-list-iphone' <<< "$OUT")" = 1 ]

# 3. A ready- file that is a link, and one whose name is not a plain file name: refused
watch "$IPHONE"
printf '%s' "$IPHONE" > "$T/planted"
ln -s "$T/planted" "$T/watch/ready-03a-link-iphone"
ready "03b two-iphone" "$IPHONE"
sleep 1
stop_watching
expect "a ready- file that is a link, or has a name that is not plain" "exit $WRC, want 1" [ "$WRC" = 1 ]
expect "  is refused" "no refusal for the link" says "refused ready-03a-link-iphone: it is not a plain file"
expect "  both of them" "no refusal for the name" says "refused ready-03b two-iphone: its name is not a plain file name"
expect "  and nothing is shot" "$(touched "$IPHONE")" [ -z "$(touched "$IPHONE")" ]

# 4. A status bar that cannot be set: the pictures are taken, and the watcher ends with 1
watch "$IPHONE" FAKE_FAIL_STATUS_BAR=1
ready 04a-clock-iphone "$IPHONE"
answered 04a-clock-iphone
stop_watching
expect "a status bar that cannot be set" "exit $WRC, want 1" [ "$WRC" = 1 ]
expect "  is said" "no such line" says "the status bar of 04a-clock-iphone was not set"

# 5. The deadline: exit 1, and said
rm -rf "$T/watch"; mkdir -p "$T/watch"
WRC=0; "$WATCHER" --watch "$T/watch" --output "$T/watched" --udid "$IPHONE" --deadline 1 > "$T/watcher.log" 2>&1 || WRC=$?
OUT="$(cat "$T/watcher.log")"
expect "the watcher at its deadline" "exit $WRC, want 1" [ "$WRC" = 1 ]
expect "  says so" "no such line" says "stopped at the deadline"

# 6. Arguments: no simulator to answer
WRC=0; OUT="$("$WATCHER" --watch "$T/watch" --output "$T/watched" --deadline 5 2>&1)" || WRC=$?
expect "a watcher with no --udid" "exit $WRC, want 2" [ "$WRC" = 2 ]

# MARK: - The runner

# 7. The whole walk in its pieces: every method once at each text size on both devices, in the order erase, boot,
#    build, test, on the walk's own simulators only
reset_simulators
OUT_DIR="$T/walk"
walk -- --output "$OUT_DIR"
want="$(for method in $METHODS; do for device in iphone ipad; do for size in usual large; do
    echo "$device $size $method"; done; done; done | sort)"
expect "the whole walk" "exit $RC" [ "$RC" = 0 ]
expect "  runs every test method once at each text size on both devices" \
    "the tests run differ: $(diff <(tests_run) <(echo "$want") | head -n 5)" \
    [ "$(tests_run)" = "$want" ]
expect "  takes a light and a dark picture of every stop" "$(find "$OUT_DIR/png" -name '*.png' | wc -l) pictures" \
    [ "$(find "$OUT_DIR/png" -name '*.png' | wc -l)" -eq $((METHOD_COUNT * 8)) ]
expect "  keeps the stops of each device in the output" "$(wc -l < "$OUT_DIR/stops-iphone.txt" 2>&1) stops of the iPhone" \
    eval '[ "$(wc -l < "$OUT_DIR/stops-iphone.txt")" -eq $((METHOD_COUNT * 2)) ] \
        && [ "$(wc -l < "$OUT_DIR/stops-ipad.txt")" -eq $((METHOD_COUNT * 2)) ]'
expect "  and a stop at the large text size ends in -ax" "$(grep -c -- '-ax$' "$OUT_DIR/stops-iphone.txt") of them" \
    [ "$(grep -c -- '-ax$' "$OUT_DIR/stops-iphone.txt")" = "$METHOD_COUNT" ]
expect "  says a line for each piece" "$(grep -c ' piece [0-9][0-9]: passed, ' <<< "$OUT") lines" \
    [ "$(grep -c ' piece [0-9][0-9]: passed, ' <<< "$OUT")" = "$PIECE_COUNT" ]
expect "  ends saying that every piece passed" "the last line: $(tail -n 1 <<< "$OUT")" \
    grep -q "every piece passed" <<< "$(tail -n 1 <<< "$OUT")"
editor="$(cat "$OUT_DIR"/pieces/04/stops-iphone.txt "$OUT_DIR"/pieces/05/stops-iphone.txt 2>/dev/null | tr '\n' ' ')"
expect "  takes the editor's two text sizes in two pieces" "pieces 04 and 05 hold: $editor" \
    [ "$editor" = "test03TheEditor test03TheEditor-ax " ]
expect "  builds once" "$(count 'xcodebuild build-for-testing') builds" [ "$(count 'xcodebuild build-for-testing')" = 1 ]
expect "  erases each simulator before each piece" "$(count "xcrun simctl erase $IPHONE") erases of the iPhone" \
    eval '[ "$(count "xcrun simctl erase $IPHONE")" = "$PIECE_COUNT" ] && [ "$(count "xcrun simctl erase $(ipad)")" = "$PIECE_COUNT" ]'
first_erase="$(line_of "xcrun simctl erase $IPHONE")"; first_boot="$(line_of "xcrun simctl boot $IPHONE")"
first_build="$(line_of "xcodebuild build-for-testing")"; first_test="$(line_of "id=$IPHONE -resultBundlePath")"
expect "  erases, boots, builds and tests, in that order" \
    "erase at line $first_erase, boot $first_boot, build $first_build, test $first_test" \
    eval '[ "${first_erase:-0}" -gt 0 ] && [ "$first_erase" -lt "${first_boot:-0}" ] && [ "$first_boot" -lt "${first_build:-0}" ] \
    && [ "$first_build" -lt "${first_test:-0}" ]'
expect "  makes the iPad's simulator with the reserved name, on the runtime asked for" "$(grep 'simctl create' "$LOG")" \
    called "xcrun simctl create $IPAD_NAME iPad Pro 13-inch (M5) com.apple.CoreSimulator.SimRuntime.iOS-26-5"
expect "  and makes nothing else" "$(count 'simctl create') simulators made" [ "$(count 'simctl create')" = 1 ]
expect "  leaves the other simulators alone" "$(touched "$OTHER_RUNTIME"; touched "$THEIRS")" \
    [ -z "$(touched "$OTHER_RUNTIME")$(touched "$THEIRS")" ]
expect "  gives the test a folder of its own, made from the walk's template, mode 700" \
    "$(grep '^mode ' "$LOG" | sort -u | head -n 3)" \
    eval '[ -z "$(grep "^mode " "$LOG" | grep -v "^mode $STATE/prestocv-screen-walk\.[^ /]* drwx------$")" ] && [ -n "$(grep "^mode " "$LOG")" ]'
expect "  and removes it" "$(ls "$STATE" | grep prestocv-screen-walk)" [ -z "$(ls "$STATE" | grep prestocv-screen-walk)" ]
expect "  shuts its simulators down at the end" "the last calls: $(grep '^xcrun' "$LOG" | tail -n 2)" \
    [ "$(grep '^xcrun' "$LOG" | tail -n 2 | sort)" = "$(printf 'xcrun simctl shutdown %s\n' "$IPHONE" "$(ipad)" | sort)" ]

# 8. Pieces that fail: the others still run, and the walk names the failed ones and exits 1
OUT_DIR="$T/failing"
walk "FAKE_FAIL_METHODS=$(first_method 02) $(first_method 06)" -- --output "$OUT_DIR" --pieces 02,04,06,09
expect "pieces that fail" "exit $RC, want 1" [ "$RC" = 1 ]
expect "  do not stop the others" "the tests run: $(tests_run | awk '{print $3}' | sort -u | tr '\n' ' ')" \
    grep -q " $(first_method 09)$" <<< "$(tests_run)"
expect "  are named" "the last lines: $(tail -n 2 <<< "$OUT")" grep -q "FAILED pieces: 02 06$" <<< "$(tail -n 2 <<< "$OUT")"
expect "  with the command that takes them again" "the last line: $(tail -n 1 <<< "$OUT")" \
    says "then run them again: the same command with --pieces 02,06"

# 9. The failed pieces again, into the same folder: only them, the earlier tries kept, every stop still listed
walk -- --output "$OUT_DIR" --pieces 02,06
expect "the failed pieces again" "exit $RC" [ "$RC" = 0 ]
expect "  run only those pieces" "the tests run: $(tests_run | awk '{print $3}' | sort -u | tr '\n' ' ')" \
    [ "$(tests_run | awk '{print $3}' | sort -u)" \
        = "$(for nn in 02 06; do for token in ${PIECES[$((10#$nn - 1))]}; do echo "${token%%:*}"; done; done | sort -u)" ]
expect "  keep the earlier tries" "$(ls "$OUT_DIR/pieces")" [ "$(find "$OUT_DIR/pieces" -maxdepth 1 -name '0[26]-try-*' | wc -l)" -eq 2 ]
expect "  and list the stops of every piece taken" "$(wc -l < "$OUT_DIR/stops-iphone.txt") stops" \
    [ "$(wc -l < "$OUT_DIR/stops-iphone.txt")" -eq "$(cat "$OUT_DIR"/pieces/0[2469]/stops-iphone.txt | wc -l)" ]

# 10. A test method that the pieces do not list, or that the walk no longer has: exit 2, named, nothing run
cp "$SWIFT" "$T/more.swift"; echo "    func test99ANewStop() {}" >> "$T/more.swift"
walk "SCREEN_WALK_SWIFT=$T/more.swift" -- --output "$T/more"
expect "a test method the pieces do not list" "exit $RC, want 2" [ "$RC" = 2 ]
expect "  is named at both text sizes" "$(grep -c '^> test99ANewStop' <<< "$OUT") lines" \
    [ "$(grep -c '^> test99ANewStop' <<< "$OUT")" -eq 2 ]
expect "  and nothing runs" "$(grep -E '^xcrun simctl (erase|create)|^xcodebuild' "$LOG" | head -n 3)" nothing_done
gone="$(first_method 07)"
grep -vF "func $gone(" "$SWIFT" > "$T/less.swift"
walk "SCREEN_WALK_SWIFT=$T/less.swift" -- --output "$T/less"
expect "a method the walk no longer has" "exit $RC, want 2" [ "$RC" = 2 ]
expect "  is named at both text sizes" "$(grep -c "^< $gone " <<< "$OUT") lines" [ "$(grep -c "^< $gone " <<< "$OUT")" = 2 ]

# 11. A piece that does not exist, or that is not two digits
walk -- --output "$T/pieces" --pieces "$(printf '%02d' $((PIECE_COUNT + 1)))"
expect "no such piece" "exit $RC, want 2" [ "$RC" = 2 ]
walk -- --output "$T/pieces" --pieces 4
expect "a piece of one digit" "exit $RC, want 2" [ "$RC" = 2 ]
expect "  runs nothing" "$(grep -E '^xcrun simctl (erase|create)|^xcodebuild' "$LOG" | head -n 3)" nothing_done

# 12. --before-piece: asked before each piece, with its number; a piece whose command fails is not run, and is named
walk "HOOK_LOG=$T/hook.log" -- --output "$T/hook" --pieces 01,02 \
    --before-piece 'echo "asked for $SCREEN_WALK_PIECE" >> "$HOOK_LOG"; [ "$SCREEN_WALK_PIECE" != 02 ]'
expect "a --before-piece that fails" "exit $RC, want 1" [ "$RC" = 1 ]
expect "  is asked before each piece, with its number" "$(cat "$T/hook.log" 2>&1)" \
    [ "$(cat "$T/hook.log" 2>/dev/null)" = "$(printf 'asked for 01\nasked for 02')" ]
expect "  leaves its piece not run" "the tests run: $(tests_run | awk '{print $3}' | sort -u | tr '\n' ' ')" \
    eval '[ -z "$(tests_run | grep " $(first_method 02)$")" ] && [ "$(count "xcrun simctl erase $IPHONE")" = 1 ]'
expect "  and says so" "no such line" says "piece 02: not run: --before-piece failed"
expect "  and names it" "the last lines: $(tail -n 2 <<< "$OUT")" grep -q "FAILED pieces: 02$" <<< "$(tail -n 2 <<< "$OUT")"

# 13. A shared folder that already existed, or that is a link: refused, left as it was, and the piece is not run
walk FAKE_SHARED=existing -- --output "$T/existing" --pieces 01
expect "a shared folder that existed" "exit $RC, want 1" [ "$RC" = 1 ]
expect "  is refused" "no such line" says "refused the shared folder $STATE/existing"
expect "  and kept as it was" "$(ls "$STATE/existing" 2>&1)" [ -e "$STATE/existing/planted" ]
expect "  and no test runs" "$(grep '^test ' "$LOG" | head -n 2)" [ "$(count 'xcodebuild test-without-building')" = 0 ]
walk FAKE_SHARED=link -- --output "$T/link" --pieces 01
expect "a shared folder that is a link" "exit $RC, want 1" [ "$RC" = 1 ]
expect "  is refused" "no such line" says "refused the shared folder $STATE/link"
expect "  and kept as it was" "$(ls -l "$STATE" 2>&1)" eval '[ -L "$STATE/link" ] && [ -d "$STATE/elsewhere" ]'
expect "  and no test runs" "$(grep '^test ' "$LOG" | head -n 2)" [ "$(count 'xcodebuild test-without-building')" = 0 ]

# 14. A Mac that cannot run the walk: each lack is said on its own, before anything is erased or made
precheck() {  # <name> <the words it must say> <environment...> -- <arguments...>
    local name="$1" words="$2"; shift 2
    walk "$@"
    expect "$name" "exit $RC, want 2" [ "$RC" = 2 ]
    expect "  says so" "no \"$words\"" says "$words"
    expect "  before anything is erased or made" "$(grep -E '^xcrun simctl (erase|create)|^xcodebuild' "$LOG" | head -n 3)" \
        nothing_done
}
reset_simulators
precheck "no Xcode" "xcodebuild does not run here" FAKE_NO_XCODE=1 -- --output "$T/mac"
precheck "no runtime of the iOS asked for" "this Mac has no iOS 25.0 simulator runtime" -- --output "$T/mac" --ios 25.0
precheck "no device type of the iPhone asked for" 'no simulator of the type "iPhone 99"' -- --output "$T/mac" --iphone "iPhone 99"
precheck "no device type of the iPad asked for" 'no simulator of the type "iPad 99"' -- --output "$T/mac" --ipad "iPad 99"
precheck "the same device type for the iPhone and the iPad" '--iphone and --ipad name the same device type, "iPhone 17 Pro"' \
    -- --output "$T/same" --pieces 01 --ipad "iPhone 17 Pro"
expect "  before any simulator is listed" "$(grep '^xcrun simctl list devices' "$LOG")" \
    eval '! grep -q "^xcrun simctl list devices" "$LOG"'
mkdir -p "$T/mac"
precheck "too little free space in the output folder" "the output folder ($T/mac) has 0 GB free" "FAKE_LOW=$T/mac" -- \
    --output "$T/mac"
precheck "too little free space in the home folder" "the home folder" "FAKE_LOW=$HOME" -- --output "$T/mac"
mkdir -p "$T/mac/png"; : > "$T/mac/png/01a-start-iphone-light.png"
precheck "a whole walk into a folder with pictures" "already holds pictures" -- --output "$T/mac"
expect "  and the walk's iPad is not made by any of them" "$(ipad)" [ -z "$(ipad)" ]

# 15. Wrong arguments
walk -- --pieces 01
expect "no --output" "exit $RC, want 2" [ "$RC" = 2 ]
expect "  prints the usage" "no usage" says "Tools/ScreenWalk/walk.sh --output <dir>"
walk -- --output "$T/args" --text-size huge
expect "a text size that is not usual, large or both" "exit $RC, want 2" [ "$RC" = 2 ]
walk -- --output "$T/args" --pieces 01 --whole
expect "--pieces with --whole" "exit $RC, want 2" [ "$RC" = 2 ]

# 16. One text size: only its tests, and a piece with none at that size is skipped
reset_simulators
walk -- --output "$T/usual" --text-size usual --pieces 04,05
expect "the usual text size only" "exit $RC" [ "$RC" = 0 ]
expect "  runs only usual tests" "$(tests_run | grep -v ' usual ' | head -n 3)" \
    eval '[ -z "$(tests_run | grep -v " usual ")" ] && [ -n "$(tests_run)" ]'
expect "  and skips a piece with none" "no such line" says "piece 05: nothing at the usual text size; skipped"

# 17. --whole: the whole class at each text size, on both devices, in pieces/whole
walk -- --output "$T/whole" --whole
expect "the walk taken whole" "exit $RC" [ "$RC" = 0 ]
expect "  runs the class at each text size on each device" "$(grep '^test ' "$LOG" | awk '{print $3, $5}' | sort | tr '\n' ' ')" \
    [ "$(tests_run)" = "$(printf '%s\n' "ipad large ALL" "ipad usual ALL" "iphone large ALL" "iphone usual ALL")" ]
expect "  takes every picture" "$(find "$T/whole/png" -name '*.png' | wc -l) pictures" \
    [ "$(find "$T/whole/png" -name '*.png' | wc -l)" -eq $((METHOD_COUNT * 8)) ]
expect "  into pieces/whole" "$(ls "$T/whole/pieces")" [ -f "$T/whole/pieces/whole/stops-ipad.txt" ]
# A whole walk that fails: the way to take it again is a new folder, or the pieces; --pieces takes no "whole"
walk "FAKE_FAIL_METHODS=$(first_method 02)" -- --output "$T/whole-failed" --whole --text-size usual
expect "a walk taken whole that fails" "exit $RC, want 1" [ "$RC" = 1 ]
expect "  says to take it again into a new folder, or in pieces" "the last line: $(tail -n 1 <<< "$OUT")" \
    says "then take the walk again into a new folder, or take it in pieces with --pieces instead of --whole"
expect "  and not with --pieces whole" "the last line: $(tail -n 1 <<< "$OUT")" eval '! says "--pieces whole"'

# 18. A build that fails: no test runs, and every piece is named
walk FAKE_FAIL_BUILD=1 -- --output "$T/build" --pieces 01,02
expect "a build that fails" "exit $RC, want 1" [ "$RC" = 1 ]
expect "  runs no test" "$(grep '^test ' "$LOG" | head -n 2)" [ "$(count 'xcodebuild test-without-building')" = 0 ]
expect "  is said, and names every piece" "the last lines: $(tail -n 3 <<< "$OUT")" \
    grep -q "FAILED pieces: 01; not run after the failed build: 02$" <<< "$OUT"

# 19. A watcher that fails (its status bars could not be set) fails its piece
walk FAKE_FAIL_STATUS_BAR=1 -- --output "$T/clock" --pieces 01
expect "a watcher that fails" "exit $RC, want 1" [ "$RC" = 1 ]
expect "  fails its piece, and says which" "no such line" says "the watcher of the iPhone failed"

# 20. A signal once the tests run: the tests stop, the watchers end on finished, the shared folder goes, the simulators
#     shut down. The build takes 11 s, as on a loaded machine: the signal waits for the tests, however long they take.
: > "$LOG"; rm -f "$STATE"/hanging-*
FAKE_HANG=1 FAKE_BUILD_SECONDS=11 "$WALK" --output "$T/signal" --pieces 01 > "$T/signal.log" 2>&1 < /dev/null &
walking=$!; LIVE="$LIVE $walking"
started=no; while_walking "$walking" both_tests_hang && started=yes
hanging="$(cat "$STATE"/hanging-* 2>/dev/null | tr '\n' ' ')"
kill -TERM "$walking" 2>/dev/null
RC=0; wait "$walking" || RC=$?
OUT="$(cat "$T/signal.log")"
expect "a walk stopped by a signal once its tests run" "the stand-in tests never started: the walk ended, or ran 120 s, first" \
    [ "$started" = yes ]
expect "  exits with the signal's code" "exit $RC, want 143" [ "$RC" = 143 ]
expect "  stops the tests" "still running: $(for pid in $hanging; do kill -0 "$pid" 2>/dev/null && echo "$pid"; done)" \
    [ -z "$(for pid in $hanging; do kill -0 "$pid" 2>/dev/null && echo "$pid"; done)" ]
expect "  ends the watchers on finished" "$(tail -n 1 "$T/signal/pieces/01/watcher-iphone.log" 2>&1)" \
    eval 'grep -q "finished after" "$T/signal/pieces/01/watcher-iphone.log" \
        && grep -q "finished after" "$T/signal/pieces/01/watcher-ipad.log"'
expect "  removes the shared folder" "$(ls "$STATE" | grep prestocv-screen-walk)" [ -z "$(ls "$STATE" | grep prestocv-screen-walk)" ]
expect "  shuts the simulators down" "no shutdown after the signal" called "xcrun simctl shutdown $IPHONE"
expect "  and says why it ended" "no such line" says "stopped by a signal (exit 143)"

# 21. A second signal while the cleanup waits (here for tests that ignore TERM): the cleanup still ends, and the walk
#     exits with the first signal's code
: > "$LOG"; rm -f "$STATE"/hanging-*
FAKE_HANG=stubborn "$WALK" --output "$T/signals" --pieces 01 > "$T/signals.log" 2>&1 < /dev/null &
walking=$!; LIVE="$LIVE $walking"
started=no; while_walking "$walking" both_tests_hang && started=yes
groups="$(cat "$STATE"/hanging-* 2>/dev/null | tr '\n' ' ')"
kill -TERM "$walking" 2>/dev/null
# The cleanup has begun once a test got its TERM. The second signal is HUP: a job started with & by a script ignores
# INT from its start, and a trap cannot catch a signal ignored from the start.
begun=no; while_walking "$walking" cleanup_began && begun=yes
kill -HUP "$walking" 2>/dev/null
RC=0; wait "$walking" || RC=$?
OUT="$(cat "$T/signals.log")"
# shut_down_after_the_signal <udid>: a shutdown of that simulator once the cleanup had begun
shut_down_after_the_signal() {
    awk -v want="xcrun simctl shutdown $1" 'index($0, "stand-in test ignored TERM") { begun = 1 }
        begun && $0 == want { found = 1 } END { exit !found }' "$LOG"
}
expect "a second signal during the cleanup, once the tests run" \
    "the stand-in tests never started: the walk ended, or ran 120 s, first" [ "$started" = yes ]
expect "  and once the cleanup has begun" "no test got its TERM: the walk ended, or ran 120 s, first" [ "$begun" = yes ]
expect "  exits with the first signal's code" "exit $RC, want 143" [ "$RC" = 143 ]
expect "  does not cut it short: the tests are stopped" \
    "groups still running: $(for group in $groups; do kill -0 -- "-$group" 2>/dev/null && echo "$group"; done)" \
    [ -z "$(for group in $groups; do kill -0 -- "-$group" 2>/dev/null && echo "$group"; done)" ]
expect "  the shared folder is removed" "$(ls "$STATE" | grep prestocv-screen-walk)" \
    [ -z "$(ls "$STATE" | grep prestocv-screen-walk)" ]
expect "  and every simulator is shut down" "$(grep -A 20 'ignored TERM' "$LOG" | grep shutdown)" \
    eval 'shut_down_after_the_signal "$IPHONE" && shut_down_after_the_signal "$(ipad)"'
# What a cleanup cut short leaves running: the tests that ignore TERM, and the watchers that wait for finished
for group in $groups; do kill -KILL -- "-$group" 2>/dev/null; done
pkill -KILL -f "watcher.sh --watch $STATE/" 2>/dev/null

# 21b. A simulator that does not shut down in the walk's cleanup, which ignores the signals: each shutdown there is
#      stopped at the limit, and the walk still ends
: > "$LOG"; rm -f "$STATE/hung-shutdown"
FAKE_HANG_SHUTDOWN=1 SCREEN_WALK_TEST_SIMCTL_SECONDS=2 "$WALK" --output "$T/shutdown" --pieces 01 > "$T/shutdown.log" 2>&1 \
    < /dev/null &
walking=$!; LIVE="$LIVE $walking"; began=$SECONDS
ended=no; while_walking "$walking" walk_ended "$walking" && ended=yes
took=$((SECONDS - began))
kill -KILL "$walking" 2>/dev/null
RC=0; wait "$walking" 2>/dev/null || RC=$?
hung="$(tr '\n' ' ' < "$STATE/hung-shutdown" 2>/dev/null)"
expect "a simulator that does not shut down" "the walk still ran after $took s, and was killed" [ "$ended" = yes ]
expect "  ends the walk with 0" "exit $RC (the hung calls: ${hung:-none})" eval '[ "$RC" = 0 ] && [ -n "$hung" ]'
expect "  has each of its shutdown calls ended" \
    "still running: $(for pid in $hung; do kill -0 "$pid" 2>/dev/null && echo "$pid"; done)" \
    [ -z "$(for pid in $hung; do kill -0 "$pid" 2>/dev/null && echo "$pid"; done)" ]
for pid in $hung; do kill -KILL "$pid" 2>/dev/null; done

# 22. The watcher, on a simulator that stops answering: a simctl call that does not end (here a screenshot) is stopped
#     at the limit and its stop answered; the simulator is then lost, so every later stop is answered at once, with no
#     call, no pause and no picture, and the watcher ends with 1. With the pauses, which a lost simulator skips.
rm -f "$STATE/hung-screenshot"
watch "$IPHONE" FAKE_HANG_SCREENSHOT=1 SCREEN_WALK_TEST_SIMCTL_SECONDS=2 SCREEN_WALK_TEST_NO_PAUSE=
began=$SECONDS
ready 22a-hang-iphone "$IPHONE"
answered 22a-hang-iphone; first=$((SECONDS - began))
calls="$(grep -c '^xcrun' "$LOG")"; last_call="$(grep '^xcrun' "$LOG" | tail -n 1)"
ready 22b-later-iphone "$IPHONE"; ready 22c-later-iphone "$IPHONE"
answered 22b-later-iphone 30 && answered 22c-later-iphone 30; later=$?
later_calls=$(($(grep -c '^xcrun' "$LOG") - calls))
# Ended on finished, or stopped after 5 s when it hangs, with the call it hangs in
: > "$T/watch/finished"
for tries in $(seq 1 100); do kill -0 "$WATCHING" 2>/dev/null || break; sleep 0.05; done
kill -KILL "$WATCHING" 2>/dev/null
WRC=0; wait "$WATCHING" 2>/dev/null || WRC=$?
OUT="$(cat "$T/watcher.log")"
hung="$(cat "$STATE/hung-screenshot" 2>/dev/null)"
expect "a simctl call that does not end" "exit $WRC, want 1" [ "$WRC" = 1 ]
expect "  is stopped at the limit, and its stop is answered" "answered after $first s, with a limit of 2 s" [ "$first" -le 5 ]
expect "  and the call is ended" "the hung call ${hung:-(none)} still runs" eval '[ -n "$hung" ] && ! kill -0 "$hung" 2>/dev/null'
expect "  and no simctl call follows it" "the last call: $last_call" \
    [ "$last_call" = "xcrun simctl io $IPHONE screenshot $T/watched/png/22a-hang-iphone-light.png" ]
expect "  later stops are answered at once" "not within 1.5 s each" [ "$later" = 0 ]
expect "  with no call of simctl" "$later_calls calls: $(grep '^xcrun' "$LOG" | tail -n +$((calls + 1)) | head -n 3)" \
    [ "$later_calls" = 0 ]
expect "  and no picture" "$(ls "$T/watched/png")" [ -z "$(ls "$T/watched/png" | grep -- '-later-')" ]
expect "  and the log says the simulator is lost" "no such line" says "the simulator is lost"
kill -KILL "$hung" 2>/dev/null

# 23. A done- link in the watched folder is refused and never followed: one there before its stop, to a file or to
#     nothing, and one that appears while its stop is shot
watch "$IPHONE" "FAKE_PLANT_DONE=$T/planted-target"
printf 'victim\n' > "$T/victim"; rm -f "$T/nowhere" "$T/planted-target"
ln -s "$T/victim" "$T/watch/done-23a-to-a-file-iphone"
ln -s "$T/nowhere" "$T/watch/done-23b-to-nothing-iphone"
for name in 23a-to-a-file-iphone 23b-to-nothing-iphone 23c-planted-iphone; do ready "$name" "$IPHONE"; done
sleep 1
stop_watching
expect "done- links in the watched folder" "exit $WRC, want 1" [ "$WRC" = 1 ]
expect "  leave the file a link names unchanged" "it holds: $(cat "$T/victim")" [ "$(cat "$T/victim")" = victim ]
expect "  make no file where a link to nothing points" "$(ls -l "$T/nowhere" 2>&1)" [ ! -e "$T/nowhere" ]
expect "  nor where a link planted during the shots points" "$(ls -l "$T/planted-target" 2>&1)" [ ! -e "$T/planted-target" ]
expect "  and are refused" "$(grep refused <<< "$OUT")" eval 'says "refused ready-23a-to-a-file-iphone: its done- file is a link" \
    && says "refused ready-23b-to-nothing-iphone: its done- file is a link" \
    && says "refused ready-23c-planted-iphone: its done- file is a link, or could not be made"'

# 24. Links in the shared folder are refused and never followed by the runner too: a finished link to a file, and a
#     stops- link to another, both left by the test; the piece fails
printf 'victim\n' > "$STATE/victim"; printf 'secret\n' > "$STATE/secret"
walk FAKE_PLANT_LINKS=1 -- --output "$T/linked" --pieces 01 --text-size usual
expect "links in the shared folder, for the runner" "exit $RC, want 1" [ "$RC" = 1 ]
expect "  leave the file a finished link names unchanged" "it holds: $(cat "$STATE/victim")" \
    [ "$(cat "$STATE/victim")" = victim ]
expect "  copy nothing a stops- link names" "$(cat "$T"/linked/pieces/01/stops-*.txt 2>&1)" \
    eval '! cat "$T"/linked/pieces/01/stops-*.txt 2>/dev/null | grep -q secret'
expect "  and are refused" "$(grep FAILED <<< "$OUT")" eval 'says "iphone/finished in the shared folder is a link" \
    && says "iphone/stops-iphone.txt in the shared folder is a link"'

echo "screen-walk selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]
