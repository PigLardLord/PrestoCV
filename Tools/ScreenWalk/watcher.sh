#!/bin/bash
# Shoots one simulator in light and in dark at each stop of the screen walk. Tools/ScreenWalk/walk.sh starts one watcher
# for each device of a piece; it can also be run alone, beside a run of the walk's test.
#
#   Tools/ScreenWalk/watcher.sh --watch <folder> --output <dir> --udid <udid> [--udid <udid>...] --deadline <seconds>
#
# The walk's test (PrestoCVNextUITests/ScreenWalkUITests.swift) stops at each screen: it writes
# <folder>/ready-<stop>-<device> holding its simulator's UDID, and waits for <folder>/done-<stop>-<device>. For each
# ready- file that has no done- file yet, the watcher sets that simulator's status bar (9:41 on a fixed day, full
# battery and signal), switches it to light, shoots <dir>/png/<stop>-<device>-light.png with `simctl io screenshot`,
# switches it to dark, shoots <dir>/png/<stop>-<device>-dark.png, switches it back to light and writes the done- file.
# XCUITest's own captures stay light whatever the appearance: that is why the pictures are taken from outside the test.
#
# It answers only the simulators named with --udid, and writes only under <dir>/png. A ready- file that names another
# simulator, that is not a plain file, or whose name is not a plain file name (letters, digits, ".", "_" and "-") is
# refused, and so is a stop whose done- file is a link (never written through): it is logged and not answered, so that
# the test reports that stop as not shot.
#
# Each simctl call has SIMCTL_SECONDS (30 s). A call that runs out of time is stopped, and the simulator counts as lost:
# no simctl call of it is made any more, and that stop and every later one are answered at once without pictures, each
# said in the log, so that the test does not wait 90 s at each of them.
#
# It ends when <folder>/finished appears (walk.sh writes it once the test run has ended): exit 0, or 1 when a status bar
# could not be set (that picture shows the real clock), an appearance could not be switched, a picture could not be taken,
# a simctl call ran out of time or a ready- file was refused. At the deadline it stops with exit 1. Exit 2: the arguments
# are wrong.
# For its self-test (Tools/ScreenWalk/selftest.sh): SCREEN_WALK_TEST_NO_PAUSE=1 leaves out the pauses that let the
# screen settle after a switch of appearance, and SCREEN_WALK_TEST_SIMCTL_SECONDS=<1 to 29> lowers SIMCTL_SECONDS.
set -euo pipefail

# The day of the status bar's clock: the iPad's bar shows the date beside the time, so pictures taken on two days would
# differ in every iPad file without it.
DAY=2026-12-10
# The longest a simctl call may take: a status bar, a switch of appearance or a screenshot takes seconds, and one that
# takes longer is on a simulator that no longer answers. The self-test may only lower it.
SIMCTL_SECONDS=30
case "${SCREEN_WALK_TEST_SIMCTL_SECONDS:-}" in [1-9]|[12][0-9]) SIMCTL_SECONDS=$SCREEN_WALK_TEST_SIMCTL_SECONDS ;; esac

usage() { awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0" >&2; exit 2; }
refuse() { echo "watcher: $*" >&2; exit 2; }

# pause <seconds>: lets the screen settle after a switch of appearance; none on a lost simulator, whose stops are answered
# at once
pause() { [ "${SCREEN_WALK_TEST_NO_PAUSE:-}" = 1 ] || [ "$LOST" = 1 ] || sleep "$1"; }

# touch_plain <file>: <file> made where nothing is, or kept when it is a plain file; 1 when it is a link, which is refused
# and never followed (the test writes into the watched folder). set -C makes a new file with O_EXCL, which fails on a
# link even to nothing, so that a link that appears after the check is not written through either.
touch_plain() {
    [ ! -L "$1" ] || return 1
    ( set -C; : > "$1" ) 2>/dev/null || { [ -f "$1" ] && [ ! -L "$1" ]; }
}

# quietly <command...>: the command, its output left out
quietly() { "$@" >/dev/null 2>&1; }

# simctl_step <what failed> <command...>: one simctl call of a stop, given SIMCTL_SECONDS; when it fails it says <what
# failed> and counts a problem. A call that runs out of time leaves the simulator lost (LOST=1): no call is made after it.
simctl_step() {
    local what="$1" status=0
    shift
    [ "$LOST" = 0 ] || return 0
    simulator_within "$SIMCTL_SECONDS" "$@" || status=$?
    [ "$status" != 0 ] || return 0
    BAD=$((BAD + 1))
    if [ "$status" = 124 ]; then
        LOST=1
        echo "$what: simctl gave no answer in $SIMCTL_SECONDS s, so the simulator is lost; no stop is shot from now on"
    else
        echo "$what"
    fi
}

# plain_name <name>: a name that can be put in a path under <dir>/png as it is
plain_name() {
    case "$1" in
        ''|.*|*[!A-Za-z0-9._-]*) return 1 ;;
    esac
}

# accepted <udid>: one of the simulators named with --udid
accepted() {
    local udid
    for udid in "${UDIDS[@]}"; do [ "$udid" != "$1" ] || return 0; done
    return 1
}

# refuse_stop <name> <why>: the ready- file is not answered; said once
refuse_stop() {
    echo "$(date +%H:%M:%S) refused ready-$1: $2; not answered"
    REFUSED="$REFUSED$1 "
    BAD=$((BAD + 1))
}

# shoot <udid> <name>: the two pictures of a stop, and the simulator back in light
shoot() {
    local udid="$1" name="$2" pictures="$OUTPUT/png"
    simctl_step "the status bar of $name was not set (simctl status_bar failed)" \
        quietly simulator_status_bar "$udid" "$WHEN"
    simctl_step "$name: the switch to light failed" xcrun simctl ui "$udid" appearance light
    pause 1
    simctl_step "the light picture of $name failed" quietly xcrun simctl io "$udid" screenshot "$pictures/$name-light.png"
    simctl_step "$name: the switch to dark failed" xcrun simctl ui "$udid" appearance dark
    pause 3
    simctl_step "the dark picture of $name failed" quietly xcrun simctl io "$udid" screenshot "$pictures/$name-dark.png"
    simctl_step "$name: the switch back to light failed" xcrun simctl ui "$udid" appearance light
    pause 1.5
}

main() {
    local here file name udid start shots=0
    here="$(cd "$(dirname "$0")" && pwd)"
    . "$here/../Release/simulator.sh"

    WATCH=""; OUTPUT=""; DEADLINE=""; UDIDS=()
    while [ $# -gt 0 ]; do
        case "$1" in
            --watch|--output|--udid|--deadline) [ $# -ge 2 ] || refuse "$1 needs a value" ;;
            *) usage ;;
        esac
        case "$1" in
            --watch) WATCH="$2" ;;
            --output) OUTPUT="$2" ;;
            --udid) UDIDS+=("$2") ;;
            --deadline) DEADLINE="$2" ;;
        esac
        shift 2
    done
    [ -n "$WATCH" ] && [ -n "$OUTPUT" ] && [ -n "$DEADLINE" ] && [ ${#UDIDS[@]} -gt 0 ] || usage
    case "$DEADLINE" in ''|*[!0-9]*|0) refuse "--deadline: \"$DEADLINE\" is not a number of seconds" ;; esac
    [ -d "$WATCH" ] && [ ! -L "$WATCH" ] || refuse "--watch: $WATCH is not a folder"
    mkdir -p "$OUTPUT/png" || refuse "--output: cannot make $OUTPUT/png"
    WHEN="$(simulator_status_bar_time "$DAY")" || refuse "the time of the status bar could not be read for $DAY"

    BAD=0; REFUSED=" "; LOST=0; start=$SECONDS
    echo "$(date +%H:%M:%S) watching $WATCH for $DEADLINE s, for ${UDIDS[*]}; status bar $WHEN; pictures into $OUTPUT/png"
    while [ $((SECONDS - start)) -lt "$DEADLINE" ]; do
        for file in "$WATCH"/ready-*; do
            [ -e "$file" ] || [ -L "$file" ] || continue
            name="${file##*/ready-}"
            case "$REFUSED" in *" $name "*) continue ;; esac
            if [ -L "$WATCH/done-$name" ]; then refuse_stop "$name" "its done- file is a link"; continue; fi
            [ ! -e "$WATCH/done-$name" ] || continue
            if ! plain_name "$name"; then refuse_stop "$name" "its name is not a plain file name"; continue; fi
            if [ -L "$file" ] || [ ! -f "$file" ]; then refuse_stop "$name" "it is not a plain file"; continue; fi
            udid="$(tr -d '[:space:]' < "$file")" || udid=""
            if ! accepted "$udid"; then refuse_stop "$name" "it names the simulator '$udid', not one of this walk"; continue; fi
            shoot "$udid" "$name"
            if ! touch_plain "$WATCH/done-$name"; then
                refuse_stop "$name" "its done- file is a link, or could not be made"
                continue
            fi
            if [ "$LOST" = 0 ]; then
                shots=$((shots + 1))
                echo "$(date +%H:%M:%S) shot $name"
            else
                echo "$(date +%H:%M:%S) answered $name, not shot: the simulator is lost"
            fi
        done
        if [ -e "$WATCH/finished" ]; then
            echo "$(date +%H:%M:%S) finished after $shots stops, $BAD problems"
            if [ "$BAD" = 0 ]; then return 0; fi
            return 1
        fi
        sleep 0.25
    done
    echo "$(date +%H:%M:%S) stopped at the deadline ($DEADLINE s) after $shots stops"
    return 1
}
main "$@"; exit $?
