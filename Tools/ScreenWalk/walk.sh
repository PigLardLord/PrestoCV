#!/bin/bash
# Takes the screen walk: a picture of every stop of the app's walk test (PrestoCVNextUITests/ScreenWalkUITests.swift),
# in light and in dark, on an iPhone and an iPad simulator at once, at the usual text size and at a large one.
#
#   Tools/ScreenWalk/walk.sh --output <dir> [--iphone <device type>] [--ipad <device type>] [--ios <version>]
#                            [--text-size usual|large|both] [--pieces <nn>,<nn>... | --whole] [--before-piece <command>]
#
# Runs on a Mac with Xcode. docs/ci.md, section "The screen walk", says what to have first, how long a walk takes and
# how to read its pictures. Defaults: --iphone "iPhone 17 Pro", --ipad "iPad Pro 13-inch (M5)", --ios 26.5,
# --text-size both, and every piece.
#
# Simulators. The walk uses one simulator per device, named "PrestoCV walk <device type> (iOS <version>)", made on the
# first run. That name is reserved to the walk: it erases those two simulators before each piece and touches no other.
#
# Pieces. The walk runs in the fixed pieces of PIECES below, each on simulators erased just before it, so that two walks
# taken in the same pieces compare picture by picture. Every test method of the walk must be in the pieces once at each
# text size, or the walk stops with exit 2 before anything else. --pieces runs some of them again into the same <dir>;
# the earlier try of a piece is kept beside it as pieces/<nn>-try-<time>. --whole runs the whole class at once at each
# text size: quicker, but compare it only with another walk taken whole.
#
# Each piece: the --before-piece command, when given (run with sh -c, with SCREEN_WALK_PIECE=<nn> in its environment;
# when it fails the piece is not run: a hook for a Mac that other runs share, to wait until it is free); both simulators
# erased and booted; the build (build-for-testing of the PrestoCV scheme's ScreenWalk plan, once per run); then
# test-without-building on the iPhone and the iPad at once, one run per text size, each device with a watcher
# (watcher.sh) that shoots its simulator at every stop. The test and the watchers share a folder made for the piece with
# mktemp under /tmp, which the simulator sees: the test gets it as SCREEN_WALK_DIR, and the text size (usual or large)
# as SCREEN_WALK_TEXT_SIZE.
#
# Output in <dir>:
#   png/<stop>-<device>-<light|dark>.png  every picture; <device> is iphone or ipad, and a stop at the large text size
#                                         ends in -ax
#   stops-<device>.txt                    the stops the test took on that device, in the order of the pieces
#   pieces/<nn>/ (pieces/whole/)          each piece's logs, result bundles, pictures and stops
#   build/, build.log                     the build, which a later run into the same <dir> reuses
# A walk of every piece, or --whole, needs a <dir> without pictures. Then, to check it and to compare two walks:
#   swift run -c release --package-path Tools/ScreenWalk screen-walk index <dir>
#   swift run -c release --package-path Tools/ScreenWalk screen-walk compare <before>/png <after>/png [--noise ...]
#
# Exit status: 0 when every piece ran and passed; 1 when a piece failed or was not run (each is named), or the build
# failed; 2 when the arguments are wrong, the pieces and the test methods differ, or this Mac cannot run the walk (no
# Xcode, no runtime or device type, not enough free disk): all of these are found before any simulator is erased.
# Tools/ScreenWalk/selftest.sh tests it with stand-ins for xcrun and xcodebuild; SCREEN_WALK_SWIFT names another file
# to read the test methods from.
# The body is one function, and the call and the exit share the last line: bash reads a script as it runs it, so an
# edit of this file during a walk must not change the walk.
set -euo pipefail

# The pieces. A bare method runs at both text sizes; <method>:usual and <method>:large at one of them (the editor's
# tests take about 6.5 minutes at the usual size and 8 at the large one). A piece run on its own takes 11 to 15 minutes
# on a Mac mini, 3 to 5.5 of them in the build step, which then waits for the simulators just erased even when it
# compiles nothing (docs/ci.md, "How long it takes").
PIECES=(
    "test01FirstRunTheWaysToStartAndTheImport test01bFirstRunWithoutExamples"
    "test02TheListItsActionsAndSettings test02bTheEmptyList"
    "test02cTheUnreadableNotice test02dTheKeptEditorAndTheFailedSave test02eTheFailedRenames test06bTheImportProblem
     test08TheLaunchThatFails test08cTheLegacyNotice"
    "test03TheEditor:usual"
    "test03TheEditor:large"
    "test04TheEntryPages test07bTheTipJarUnavailable"
    "test05TheExport test05cTheMissingDetails"
    "test06TheImportAndItsReview test06cTheScanChoiceAndTheScanRow test08bTheLegacyReport"
    "test07SettingsDiagnosticsLicencesAndTips test05bTheShareLines"
    "test07cTheSupportPage test08dTheConflictAndTheOpenedPDF"
    "test06dTheLinkedInGuide test06eTheImportSupportSheet"
)
TEST_TARGET=PrestoCVNextUITests
TEST_CLASS=ScreenWalkUITests
TEST_PLAN=ScreenWalk
# The simulators whose names start so are the walk's own
RESERVED="PrestoCV walk"
DEVICE_WORDS=(iphone ipad)
DEVICE_NAMES=(iPhone iPad)
# The free space the walk needs in the output folder (the build and the pictures) and in the home folder (the data of
# the two simulators), in GB
MIN_FREE_GB=10
# The longest a run of the tests may take at one text size before its watcher stops: a piece, the whole class
PIECE_RUN_SECONDS=2400
WHOLE_RUN_SECONDS=5400
# The longest a simctl shutdown of the cleanup may take: a simulator that no longer answers would hang it for good, and
# the cleanup ignores signals, so nothing else could end it. SCREEN_WALK_TEST_SIMCTL_SECONDS=<1 to 29> lowers it for
# the self-test, as for the watcher's calls.
SIMCTL_SECONDS=30
case "${SCREEN_WALK_TEST_SIMCTL_SECONDS:-}" in [1-9]|[12][0-9]) SIMCTL_SECONDS=$SCREEN_WALK_TEST_SIMCTL_SECONDS ;; esac

usage() { awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0" >&2; exit 2; }
refuse() { echo "screen-walk: $*" >&2; exit 2; }
say() { echo "$(date +%H:%M:%S) $*"; }

# MARK: - Arguments and the pieces

parse_arguments() {
    OUTPUT=""; TYPES=("iPhone 17 Pro" "iPad Pro 13-inch (M5)"); IOS=26.5; TEXT_SIZE=both
    PIECE_LIST=""; WHOLE=0; BEFORE_PIECE=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --whole) WHOLE=1; shift; continue ;;
            --output|--iphone|--ipad|--ios|--text-size|--pieces|--before-piece) [ $# -ge 2 ] || refuse "$1 needs a value" ;;
            *) usage ;;
        esac
        case "$1" in
            --output) OUTPUT="$2" ;;
            --iphone) TYPES[0]="$2" ;;
            --ipad) TYPES[1]="$2" ;;
            --ios) IOS="$2" ;;
            --text-size) TEXT_SIZE="$2" ;;
            --pieces) PIECE_LIST="$2" ;;
            --before-piece) BEFORE_PIECE="$2" ;;
        esac
        shift 2
    done
    [ -n "$OUTPUT" ] || usage
    case "$TEXT_SIZE" in usual|large|both) ;; *) refuse "--text-size: \"$TEXT_SIZE\" is not usual, large or both" ;; esac
    case "$IOS" in
        ''|*[!0-9.]*|.*|*.|*..*) refuse "--ios: \"$IOS\" is not a version of iOS, such as 26.5" ;;
    esac
    [ -n "${TYPES[0]}" ] && [ -n "${TYPES[1]}" ] || refuse "--iphone and --ipad need the name of a device type"
    # The two devices are two simulators, and the reserved name holds the type: one type for both would be one
    # simulator, erased and driven twice at once
    [ "${TYPES[0]}" != "${TYPES[1]}" ] || refuse "--iphone and --ipad name the same device type, \"${TYPES[0]}\": the" \
        "walk runs on two simulators of different types"
    [ "$WHOLE" = 0 ] || [ -z "$PIECE_LIST" ] || refuse "--pieces and --whole: give one of them, not both"
}

# One line "<method> <text size>" for each run of a method that the pieces ask for. A function of its own, because the
# Mac's bash 3.2 cannot read a case statement inside $( ): the ) of its patterns ends the substitution there.
piece_runs() {
    local piece token
    for piece in "${PIECES[@]}"; do
        for token in $piece; do
            case "$token" in
                *:usual) echo "${token%:usual} usual" ;;
                *:large) echo "${token%:large} large" ;;
                *) echo "$token usual"; echo "$token large" ;;
            esac
        done
    done
}

# Every test method of the walk is in the pieces once at each text size, and the pieces name no other method.
check_pieces() {
    local wanted listed expected method
    [ -f "$SWIFT" ] || refuse "no walk test at $SWIFT"
    wanted="$(grep -o 'func test[A-Za-z0-9_]*' "$SWIFT" | sed 's/^func //' | sort)" || wanted=""
    [ -n "$wanted" ] || refuse "no test method in $SWIFT"
    listed="$(piece_runs | sort)"
    expected="$(for method in $wanted; do echo "$method large"; echo "$method usual"; done | sort)"
    if [ "$listed" != "$expected" ]; then
        echo "screen-walk: the pieces and the test methods of $SWIFT differ (< only in the pieces, > only in the test):" >&2
        diff <(echo "$listed") <(echo "$expected") | grep '^[<>]' >&2 || true
        exit 2
    fi
}

# NUMBERS: the pieces this run takes, in order ("whole" for --whole)
choose_pieces() {
    local nn last chosen=" " i
    last="$(printf '%02d' "${#PIECES[@]}")"
    NUMBERS=()
    if [ "$WHOLE" = 1 ]; then
        NUMBERS=(whole)
    elif [ -n "$PIECE_LIST" ]; then
        for nn in ${PIECE_LIST//,/ }; do
            case "$nn" in
                [0-9][0-9]) [ "$((10#$nn))" -ge 1 ] && [ "$((10#$nn))" -le "${#PIECES[@]}" ] \
                    || refuse "--pieces: there is no piece $nn (01 to $last)" ;;
                *) refuse "--pieces: a piece is two digits, 01 to $last, not \"$nn\"" ;;
            esac
            case "$chosen" in *" $nn "*) refuse "--pieces names $nn twice" ;; esac
            chosen="$chosen$nn "
            NUMBERS+=("$nn")
        done
        [ ${#NUMBERS[@]} -gt 0 ] || refuse "--pieces needs at least one piece"
    else
        for i in "${!PIECES[@]}"; do NUMBERS+=("$(printf '%02d' $((i + 1)))"); done
    fi
}

# tests_of <nn|whole>: USUAL_TESTS and LARGE_TESTS, the methods to run at each text size ("-": the whole class)
tests_of() {
    local token
    USUAL_TESTS=""; LARGE_TESTS=""
    if [ "$1" = whole ]; then
        USUAL_TESTS="-"; LARGE_TESTS="-"
    else
        for token in ${PIECES[$((10#$1 - 1))]}; do
            case "$token" in
                *:usual) USUAL_TESTS="$USUAL_TESTS ${token%:usual}" ;;
                *:large) LARGE_TESTS="$LARGE_TESTS ${token%:large}" ;;
                *) USUAL_TESTS="$USUAL_TESTS $token"; LARGE_TESTS="$LARGE_TESTS $token" ;;
            esac
        done
    fi
    [ "$TEXT_SIZE" != usual ] || LARGE_TESTS=""
    [ "$TEXT_SIZE" != large ] || USUAL_TESTS=""
}

# MARK: - This Mac

# runtime_of <version>: the identifier of the newest available iOS runtime of that version (26.5 takes 26.5 and 26.5.x)
runtime_of() {
    xcrun simctl list runtimes available </dev/null | awk -v version="$1" '
        $1 == "iOS" && ($2 == version || index($2, version ".") == 1) {
            count = split($0, part, " - "); found = part[count]; sub(/[ \t].*/, "", found)
        }
        END { print found }'
}

# has_device_type <name>: this Xcode can make a simulator of that type
has_device_type() {
    xcrun simctl list devicetypes </dev/null | awk -v name="$1" '
        index($0, name " (") == 1 && substr($0, length(name) + 3) ~ /^[^ ()]+\)[ \t]*$/ { found = 1 }
        END { exit !found }'
}

# enough_disk <folder> <what it is>
enough_disk() {
    local free
    free="$(df -Pk "$1" 2>/dev/null | awk 'NR == 2 { print int($4 / 1048576) }')" || free=""
    case "$free" in ''|*[!0-9]*) refuse "the free space of $1 could not be read (df -Pk)" ;; esac
    [ "$free" -ge "$MIN_FREE_GB" ] || refuse "$2 ($1) has $free GB free; the walk needs $MIN_FREE_GB GB there"
}

# Everything the walk needs, each with its own message, before any simulator is erased
check_mac() {
    { command -v xcodebuild && xcodebuild -version; } >/dev/null 2>&1 \
        || refuse "xcodebuild does not run here: the walk needs a Mac with Xcode (docs/ci.md, \"The screen walk\")"
    RUNTIME="$(runtime_of "$IOS")" || RUNTIME=""
    [ -n "$RUNTIME" ] || refuse "this Mac has no iOS $IOS simulator runtime (xcrun simctl list runtimes): add it in" \
        "Xcode's settings, under Components, or name another with --ios"
    has_device_type "${TYPES[0]}" || refuse "this Xcode has no simulator of the type \"${TYPES[0]}\"" \
        "(xcrun simctl list devicetypes): name another with --iphone"
    has_device_type "${TYPES[1]}" || refuse "this Xcode has no simulator of the type \"${TYPES[1]}\"" \
        "(xcrun simctl list devicetypes): name another with --ipad"
    mkdir -p "$OUTPUT/png" "$OUTPUT/pieces" || refuse "cannot make the folders of $OUTPUT"
    OUTPUT="$(cd "$OUTPUT" && pwd)"
    enough_disk "$OUTPUT" "the output folder"
    enough_disk "$HOME" "the home folder, where the simulators keep their data,"
    if [ "${NUMBERS[0]}" = whole ] || [ -z "$PIECE_LIST" ]; then
        [ -z "$(ls -A "$OUTPUT/png")" ] || refuse "$OUTPUT/png already holds pictures: a walk of every piece needs a" \
            "folder of its own (--pieces takes some pieces again into it)"
    fi
}

# MARK: - The simulators

is_udid() { [[ "$1" =~ ^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$ ]]; }

# udids_named <name>: the UDID of each available simulator called exactly <name>, one per line
udids_named() {
    xcrun simctl list devices available </dev/null | awk -v name="$1" '
        { line = $0; sub(/^[ \t]+/, "", line) }
        index(line, name " (") == 1 {
            rest = substr(line, length(name) + 3)
            if (substr(rest, 37, 3) == ") (") print substr(rest, 1, 36)
        }'
}

# UDIDS and NAMES: the walk's two simulators, made when they are not there yet
find_simulators() {
    local i name found count
    UDIDS=(); NAMES=()
    for i in 0 1; do
        name="$RESERVED ${TYPES[$i]} (iOS $IOS)"
        found="$(udids_named "$name")" || refuse "the simulators could not be listed (xcrun simctl list devices)"
        count="$(printf '%s' "$found" | grep -c . || true)"
        case "$count" in
            0)
                found="$(xcrun simctl create "$name" "${TYPES[$i]}" "$RUNTIME" </dev/null 2>&1)" \
                    || refuse "the simulator \"$name\" could not be made: $found"
                is_udid "$found" || refuse "the simulator \"$name\" could not be made: $found"
                say "made the simulator \"$name\" ($found)" ;;
            1) is_udid "$found" || refuse "the simulator \"$name\" has an id that is not a UDID: $found" ;;
            *) refuse "$count simulators are named \"$name\": delete all but one (xcrun simctl delete <udid>)" ;;
        esac
        UDIDS[$i]="$found"; NAMES[$i]="$name"
    done
}

# prepare_simulator <udid>: erased, booted once its first boot has settled, the keyboard's intro seen, in light
prepare_simulator() {
    xcrun simctl shutdown "$1" >/dev/null 2>&1 || true
    xcrun simctl erase "$1" || return
    simulator_boot "$1" || return
    simulator_wait_for_first_boot "$1"
    simulator_mark_keyboard_intro_seen "$1" screen-walk || return
    xcrun simctl ui "$1" appearance light
}

# MARK: - Process groups

# start_group <log> <command...>: runs the command in the background, in a process group of its own so that it can be
# stopped as a whole, with its output in <log>. Its pid goes to STARTED, and into RUNNING until wait_group.
start_group() {
    local log="$1"; shift
    set -m
    "$@" </dev/null >"$log" 2>&1 &
    STARTED=$!
    set +m
    RUNNING="$RUNNING$STARTED "
}

# wait_group <pid>: waits for a command start_group started and returns its status
wait_group() {
    local status=0
    wait "$1" || status=$?
    RUNNING="${RUNNING/ $1 / }"
    return "$status"
}

alive() { kill -0 "$1" 2>/dev/null || kill -0 -- "-$1" 2>/dev/null; }

# touch_plain <file>: <file> made where nothing is, or kept when it is a plain file; 1 when it is a link, which is refused
# and never followed (the test can write into the shared folder). set -C makes a new file with O_EXCL, which fails on a
# link even to nothing, so that a link that appears after the check is not written through either.
touch_plain() {
    [ ! -L "$1" ] || return 1
    ( set -C; : > "$1" ) 2>/dev/null || { [ -f "$1" ] && [ ! -L "$1" ]; }
}

# stop_group <pid>: ends the process group that pid leads, and kills what is left of it after 2 s
stop_group() {
    local tries
    kill -TERM -- "-$1" 2>/dev/null || kill -TERM "$1" 2>/dev/null || true
    for tries in 1 2 3 4 5 6 7 8 9 10; do
        alive "$1" || return 0
        sleep 0.2
    done
    kill -KILL -- "-$1" 2>/dev/null || kill -KILL "$1" 2>/dev/null || true
}

# On every way out: the tests and the build stopped, the watchers told that the run is over (and stopped if they do not
# end), the shared folder removed and the walk's simulators shut down. No signal cuts the cleanup short: it ignores HUP,
# INT and TERM, and the walk exits with the status it had when the cleanup began (the first signal's). So each shutdown
# here has a time limit (SIMCTL_SECONDS): a simulator that no longer answers cannot hold the cleanup for good.
finish() {
    local status=$? pid device tries
    trap - EXIT
    trap '' HUP INT TERM
    for pid in $TESTS_RUNNING; do stop_group "$pid"; done
    if [ -n "$SHARED" ]; then
        for device in "${DEVICE_WORDS[@]}"; do
            [ ! -d "$SHARED/$device" ] || touch_plain "$SHARED/$device/finished" || true
        done
        for tries in $(seq 1 40); do
            [ -n "$(for pid in $WATCHERS_RUNNING; do alive "$pid" && echo "$pid"; done)" ] || break
            sleep 0.25
        done
    fi
    for pid in $RUNNING; do stop_group "$pid"; done
    [ -z "$SHARED" ] || rm -rf "$SHARED" || true
    for pid in ${UDIDS[@]+"${UDIDS[@]}"}; do
        simulator_within "$SIMCTL_SECONDS" xcrun simctl shutdown "$pid" >/dev/null 2>&1 || true
    done
    case "$status" in
        129|130|143) echo "screen-walk: stopped by a signal (exit $status): the tests and watchers were ended" >&2 ;;
    esac
    exit "$status"
}

# MARK: - A piece

# make_shared: SHARED, a new folder for the test and the watchers, mode 700, with an empty folder for each device.
# A folder that is a link or that held something already is refused, and left as it is.
make_shared() {
    local made
    made="$(mktemp -d /tmp/prestocv-screen-walk.XXXXXX)" || return 1
    if [ -L "$made" ] || [ ! -d "$made" ] || [ ! -O "$made" ] || [ -n "$(ls -A "$made" 2>/dev/null)" ]; then
        echo "screen-walk: refused the shared folder $made: it is not a new, empty folder of this run" >&2
        return 1
    fi
    SHARED="$made"
    chmod 700 "$SHARED" && mkdir "$SHARED/${DEVICE_WORDS[0]}" "$SHARED/${DEVICE_WORDS[1]}"
}

# device_tests <index> <piece folder>: the piece's tests on one simulator, one xcodebuild run for each text size
device_tests() {
    local i="$1" dir="$2" device="${DEVICE_WORDS[$1]}" size methods method status=0 run
    local only
    for size in usual large; do
        if [ "$size" = usual ]; then methods="$USUAL_TESTS"; else methods="$LARGE_TESTS"; fi
        [ -n "$methods" ] || continue
        only=()
        for method in $methods; do
            if [ "$method" = - ]; then only+=("-only-testing:$TEST_TARGET/$TEST_CLASS")
            else only+=("-only-testing:$TEST_TARGET/$TEST_CLASS/$method"); fi
        done
        run=0
        TEST_RUNNER_SCREEN_WALK_DIR="$SHARED" TEST_RUNNER_SCREEN_WALK_TEXT_SIZE="$size" \
            xcodebuild test-without-building "${XCODEBUILD[@]}" -destination "id=${UDIDS[$i]}" \
            -resultBundlePath "$dir/$device-$size.xcresult" -parallel-testing-enabled NO -collect-test-diagnostics never \
            "${only[@]}" </dev/null >"$dir/xcodebuild-$device-$size.log" 2>&1 || run=$?
        echo "$(date +%H:%M:%S) $device, $size text size: xcodebuild exit $run"
        [ "$run" = 0 ] || status=1
    done
    return "$status"
}

# run_piece <nn|whole>: 0 when the piece ran and passed (or has nothing at this text size), 1 when it failed or was not
# run, 3 when the build failed. Every step is checked here: set -e does not apply in a function called with ||.
run_piece() {
    local id="$1" dir="$OUTPUT/pieces/$1" began=$SECONDS i device status runs deadline problems="" stops pictures
    local missing stop prepared watcher tests early="" picture total=0 counts="" tries
    tests_of "$id"
    if [ -z "$USUAL_TESTS$LARGE_TESTS" ]; then
        say "piece $id: nothing at the $TEXT_SIZE text size; skipped"
        return 0
    fi
    if [ -e "$dir" ]; then
        mv "$dir" "$dir-try-$(date +%Y%m%d-%H%M%S)" \
            || { say "piece $id: not run: its earlier try could not be moved aside"; return 1; }
    fi
    mkdir -p "$dir/png" || { say "piece $id: not run: $dir could not be made"; return 1; }

    if [ -n "$BEFORE_PIECE" ]; then
        status=0
        start_group "$dir/before-piece.log" env SCREEN_WALK_PIECE="$id" sh -c "$BEFORE_PIECE"
        wait_group "$STARTED" || status=$?
        if [ "$status" != 0 ]; then
            say "piece $id: not run: --before-piece failed (exit $status; $(tail -n 1 "$dir/before-piece.log" | cut -c1-100))"
            return 1
        fi
    fi

    for i in 0 1; do
        start_group "$dir/prepare-${DEVICE_WORDS[$i]}.log" prepare_simulator "${UDIDS[$i]}"
        prepared[$i]=$STARTED
    done
    for i in 0 1; do
        wait_group "${prepared[$i]}" || problems="$problems; the ${DEVICE_NAMES[$i]} simulator could not be erased and \
booted (read $dir/prepare-${DEVICE_WORDS[$i]}.log)"
    done
    if [ -n "$problems" ]; then say "piece $id: not run: ${problems#; }"; return 1; fi

    if [ "$BUILT" = 0 ]; then
        say "building the $TEST_PLAN plan (log: $OUTPUT/build.log)"
        status=0
        start_group "$OUTPUT/build.log" xcodebuild build-for-testing "${XCODEBUILD[@]}" -destination "id=${UDIDS[0]}"
        wait_group "$STARTED" || status=$?
        if [ "$status" != 0 ]; then
            say "the build failed (xcodebuild exit $status); read $OUTPUT/build.log:"
            grep -m 10 'error:' "$OUTPUT/build.log" || true
            return 3
        fi
        BUILT=1
    fi

    if ! make_shared; then say "piece $id: not run: no shared folder for the test and the watchers"; return 1; fi
    runs=0
    [ -z "$USUAL_TESTS" ] || runs=$((runs + 1))
    [ -z "$LARGE_TESTS" ] || runs=$((runs + 1))
    if [ "$id" = whole ]; then deadline=$((runs * WHOLE_RUN_SECONDS)); else deadline=$((runs * PIECE_RUN_SECONDS)); fi
    for i in 0 1; do
        device="${DEVICE_WORDS[$i]}"
        start_group "$dir/watcher-$device.log" "$HERE/watcher.sh" --watch "$SHARED/$device" --output "$dir" \
            --udid "${UDIDS[$i]}" --deadline "$deadline"
        watcher[$i]=$STARTED
        WATCHERS_RUNNING="$WATCHERS_RUNNING$STARTED "
    done
    for i in 0 1; do
        start_group "$dir/tests-${DEVICE_WORDS[$i]}.log" device_tests "$i" "$dir"
        tests[$i]=$STARTED
        TESTS_RUNNING="$TESTS_RUNNING$STARTED "
    done
    # A watcher that stops before its tests end (at its deadline) leaves the test waiting 90 s at each stop: the tests
    # of that device are stopped with it.
    while alive "${tests[0]}" || alive "${tests[1]}"; do
        for i in 0 1; do
            if alive "${tests[$i]}" && ! alive "${watcher[$i]}"; then
                stop_group "${tests[$i]}"
                early="$early ${DEVICE_NAMES[$i]}"
            fi
        done
        sleep 0.5
    done
    for i in 0 1; do
        wait_group "${tests[$i]}" \
            || problems="$problems; the tests failed on the ${DEVICE_NAMES[$i]} (read $dir/xcodebuild-${DEVICE_WORDS[$i]}-*.log)"
    done
    TESTS_RUNNING=""
    for device in "${DEVICE_WORDS[@]}"; do
        touch_plain "$SHARED/$device/finished" \
            || problems="$problems; $device/finished in the shared folder is a link, refused, or could not be made"
    done
    for i in 0 1; do
        for tries in $(seq 1 120); do alive "${watcher[$i]}" || break; sleep 0.25; done
        alive "${watcher[$i]}" && stop_group "${watcher[$i]}"
        wait_group "${watcher[$i]}" \
            || problems="$problems; the watcher of the ${DEVICE_NAMES[$i]} failed (read $dir/watcher-${DEVICE_WORDS[$i]}.log)"
    done
    WATCHERS_RUNNING=""
    [ -z "$early" ] || problems="$problems; the watcher stopped at its deadline on the$early"

    # The stops each device took, and a light and a dark picture of each
    for i in 0 1; do
        device="${DEVICE_WORDS[$i]}"
        # A link in the shared folder is refused, never read
        if [ -L "$SHARED/$device/stops-$device.txt" ]; then
            problems="$problems; $device/stops-$device.txt in the shared folder is a link, refused"
        elif [ -f "$SHARED/$device/stops-$device.txt" ]; then
            cp "$SHARED/$device/stops-$device.txt" "$dir/stops-$device.txt"
        fi
        stops=0; missing=0
        if [ -f "$dir/stops-$device.txt" ]; then
            while IFS= read -r stop || [ -n "$stop" ]; do
                [ -n "$stop" ] || continue
                stops=$((stops + 1))
                for picture in light dark; do
                    [ -f "$dir/png/$stop-$device-$picture.png" ] || missing=$((missing + 1))
                done
            done < "$dir/stops-$device.txt"
        fi
        [ "$stops" != 0 ] || problems="$problems; no stop was taken on the ${DEVICE_NAMES[$i]}"
        [ "$missing" = 0 ] || problems="$problems; $missing pictures of the stops of the ${DEVICE_NAMES[$i]} are missing"
        counts="$counts, $stops stops on the ${DEVICE_NAMES[$i]}"
    done
    rm -rf "$SHARED"; SHARED=""

    # Into <dir>/png, as links where the file system allows it: the earlier try of a piece keeps its own pictures
    for picture in "$dir"/png/*.png; do
        [ -e "$picture" ] || continue
        total=$((total + 1))
        ln -f "$picture" "$OUTPUT/png/" 2>/dev/null || cp -p "$picture" "$OUTPUT/png/" \
            || problems="$problems; $picture could not be copied to $OUTPUT/png"
    done
    if [ -n "$problems" ]; then
        say "piece $id: FAILED: ${problems#; }$counts, $total pictures, $((SECONDS - began)) s"
        return 1
    fi
    say "piece $id: passed$counts, $total pictures, $((SECONDS - began)) s"
}

# stops-<device>.txt of the walk: the stops of the last try of each piece, in the order of the pieces, each once
gather_stops() {
    local device piece
    for device in "${DEVICE_WORDS[@]}"; do
        for piece in "$OUTPUT"/pieces/*; do
            case "${piece##*/}" in [0-9][0-9]|whole) ;; *) continue ;; esac
            [ ! -f "$piece/stops-$device.txt" ] || cat "$piece/stops-$device.txt"
        done | awk 'NF && !seen[$0]++' > "$OUTPUT/stops-$device.txt"
    done
}

# MARK: - The walk

main() {
    local nn status failed="" left="" pictures build_failed=0
    HERE="$(cd "$(dirname "$0")" && pwd)"
    ROOT="$(cd "$HERE/../.." && pwd)"
    . "$ROOT/Tools/Release/simulator.sh"
    parse_arguments "$@"
    SWIFT="${SCREEN_WALK_SWIFT:-$ROOT/$TEST_TARGET/$TEST_CLASS.swift}"
    check_pieces
    choose_pieces
    check_mac
    find_simulators
    XCODEBUILD=(-project "$ROOT/PrestoCV.xcodeproj" -scheme PrestoCV -testPlan "$TEST_PLAN"
        -derivedDataPath "$OUTPUT/build" -skipMacroValidation -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO)

    SHARED=""; RUNNING=" "; TESTS_RUNNING=""; WATCHERS_RUNNING=""; BUILT=0
    trap finish EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM

    say "screen walk: pieces ${NUMBERS[*]} at the $TEXT_SIZE text size into $OUTPUT"
    say "on \"${NAMES[0]}\" (${UDIDS[0]}) and \"${NAMES[1]}\" (${UDIDS[1]})"
    for nn in "${NUMBERS[@]}"; do
        # Once the build has failed, no piece can run
        if [ "$build_failed" = 1 ]; then left="$left $nn"; continue; fi
        status=0
        run_piece "$nn" || status=$?
        [ "$status" = 0 ] || failed="$failed $nn"
        [ "$status" != 3 ] || build_failed=1
    done
    gather_stops
    pictures="$(find "$OUTPUT/png" -maxdepth 1 -name '*.png' | wc -l | tr -d ' ')"
    if [ -n "$failed$left" ]; then
        say "walk ended: $pictures pictures in $OUTPUT/png; FAILED pieces:$failed${left:+; not run after the failed build:$left}"
        # --pieces takes only numbered pieces, and a whole walk needs a folder without pictures: a failed whole walk is
        # taken again into a new folder, or in pieces
        if [ "$WHOLE" = 1 ]; then
            say "read $OUTPUT/pieces/whole/, then take the walk again into a new folder, or take it in pieces with" \
                "--pieces instead of --whole"
            return 1
        fi
        failed="$(echo $failed$left | tr ' ' ',')"
        say "read $OUTPUT/pieces/<nn>/, then run them again: the same command with --pieces $failed"
        return 1
    fi
    say "walk ended: $pictures pictures in $OUTPUT/png; every piece passed"
    return 0
}
main "$@"; exit $?
