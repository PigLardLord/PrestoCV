# shellcheck shell=bash
# The simulator steps that Tools/Release/store-screenshots.sh and the screen walk (Tools/ScreenWalk/walk.sh and
# watcher.sh) share, so that both boot their simulators and set their status bar in one way. It is sourced, never run:
# it only defines functions.
#
#   . "<repository>/Tools/Release/simulator.sh"
#
# Each function checks every step and returns the status of the first one that fails, so that it does the same under
# set -e and where the caller tests its status (in an `if` or after `||`, where set -e does not apply inside a function).
# It runs on a Mac; simulator_status_bar_time and simulator_within run on Linux too, where the self-tests run with a
# stand-in xcrun.

# simulator_boot <udid>: boots the simulator and returns once it has booted
simulator_boot() {
    xcrun simctl boot "$1" || return
    xcrun simctl bootstatus "$1" -b >/dev/null
}

# simulator_wait_for_first_boot <udid> [<seconds>]: after the first boot of an erased simulator, waits until its
# first-boot migration has reached the disk (at most <seconds>, 30 by default; then it goes on, with a note).
# The migrators of that boot rewrite AppleLanguages, and a daemon started before the rewrite sees a changed locale: the
# app's install then failed, and xcodebuild with it ("Executed 0 tests"). bootstatus -b returns after the migrators, and
# their marker, AppleLanguagesSchemaVersion, reaches the preferences file a few seconds later; a second boot runs no
# migrator. Always 0: a simulator kept in another device set has no such file here, and is booted again all the same.
simulator_wait_for_first_boot() {
    local preferences="$HOME/Library/Developer/CoreSimulator/Devices/$1/data/Library/Preferences/.GlobalPreferences.plist"
    local deadline=$((SECONDS + ${2:-30}))
    until plutil -extract AppleLanguagesSchemaVersion raw "$preferences" >/dev/null 2>&1; do
        if [ "$SECONDS" -ge "$deadline" ]; then
            echo "note: the first boot of $1 wrote no AppleLanguagesSchemaVersion in ${2:-30} s; going on" >&2
            return 0
        fi
        sleep 1
    done
}

# simulator_mark_keyboard_intro_seen <udid> <tool>: on a booted simulator, marks the keyboard's first-use intro as seen,
# boots the simulator again and reads the mark back; when it is not there, says so on stderr after "<tool>: " and returns 1.
# The intro ("Speed up your typing by sliding your finger across the letters...", with Continue) can cover the keyboard
# and its Done bar on an erased simulator, and a tap on Done then misses. The keyboard of iOS 26 and 27 keeps the flag
# that it has shown the intro in com.apple.keyboard.preferences (it writes it there itself once it has shown it) and
# reads it at boot. A flag that did not reach the simulator's disk would let the intro come back, so it is read back
# after that boot.
simulator_mark_keyboard_intro_seen() {
    xcrun simctl spawn "$1" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool YES || return
    xcrun simctl shutdown "$1" || return
    simulator_boot "$1" || return
    [ "$(xcrun simctl spawn "$1" defaults read com.apple.keyboard.preferences DidShowContinuousPathIntroduction)" = 1 ] || {
        echo "$2: the keyboard's first-use intro could not be marked as seen on $1" >&2
        return 1
    }
}

# simulator_status_bar_time <YYYY-MM-DD>: 9:41 on that day, as simulator_status_bar takes it: an ISO 8601 date-time with
# fractional seconds and the offset this computer has on that day, not today's, so that the clock reads 09:41 in every
# season. simctl reads the date-time in the Mac's time zone. Without fractional seconds it refuses the string ("Invalid,
# non-ISO date/time string"), and the whole override fails, battery and signal included. A bare "9:41" would leave the
# real date on the iPad's bar, which shows the day next to the time, so that pictures of two days would differ.
# The date is read with BSD date (macOS, -j -f) or GNU date (Linux, -d).
simulator_status_bar_time() {
    local zone
    zone="$(date -j -f '%Y-%m-%d %H:%M:%S' "$1 09:41:00" +%z 2>/dev/null)" \
        || zone="$(date -d "$1 09:41:00" +%z 2>/dev/null)" \
        || return 1
    case "$zone" in
        [+-][0-9][0-9][0-9][0-9]) echo "$1T09:41:00.000${zone:0:3}:${zone:3:2}" ;;
        *) return 1 ;;
    esac
}

# simulator_status_bar <udid> <time>: the status bar of the pictures: <time> (from simulator_status_bar_time), full
# battery, full Wi-Fi and signal, and no carrier name
simulator_status_bar() {
    xcrun simctl status_bar "$1" override --time "$2" --dataNetwork wifi --wifiMode active --wifiBars 3 \
        --cellularMode active --cellularBars 4 --operatorName "" --batteryState charged --batteryLevel 100
}

# simulator_within <seconds> <command...>: the command, with no input, and its status; or 124 when it still runs after
# <seconds>, and it is then stopped with everything it started (TERM, and KILL 2 s later). A simctl call can hang for
# good on a simulator that no longer answers, and a Mac has no timeout(1). The command, which may be a function, runs in
# a process group of its own so that the stop reaches all of it; it is polled every 0.02 s, so that a quick call returns
# at once.
simulator_within() {
    local limit="$1" pid polls=0 status=0 tries
    shift
    set -m
    "$@" </dev/null &
    pid=$!
    set +m
    while kill -0 "$pid" 2>/dev/null; do
        if [ "$polls" -ge $((limit * 50)) ]; then
            kill -TERM -- "-$pid" 2>/dev/null || true
            for tries in 1 2 3 4 5 6 7 8 9 10; do
                kill -0 -- "-$pid" 2>/dev/null || break
                sleep 0.2
            done
            kill -KILL -- "-$pid" 2>/dev/null || true
            wait "$pid" 2>/dev/null || true
            return 124
        fi
        sleep 0.02
        polls=$((polls + 1))
    done
    wait "$pid" || status=$?
    return "$status"
}
