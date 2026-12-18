# The screen walk

The screen walk takes a picture of every screen of the app, in light and in dark, on an iPhone and an iPad simulator,
at the usual text size and at a large one. Two walks, one before a change of the look and one after it, show picture by
picture what the change moved. It runs only when someone asks for it: no test plan of the usual runs and no check of a
pull request runs it. [docs/ci.md, "The screen walk"](../../docs/ci.md#the-screen-walk) says what to have first, how
long a walk takes and how to read its result.

| File | What it is |
|---|---|
| `walk.sh` | The runner, on a Mac: builds the walk's test once, then runs it in fixed pieces on two simulators of its own, with a watcher for each. Its header lists every option. |
| `watcher.sh` | Started by `walk.sh`, one for each device: at each stop of the test it sets the status bar to 9:41 on a fixed day and shoots the simulator in light and in dark. It gives each `simctl` call 30 s, and answers every later stop at once, without pictures, once a call has run out of time. |
| `selftest.sh` | The self-test of both scripts, with stand-ins for Xcode's tools. It runs on any computer, and `Tools/check-linux.sh` runs it. |
| `Package.swift`, `Sources/`, `Tests/` | `screen-walk`, the tool that checks a walk (`index`) and compares two (`compare`). |

The walk itself is `PrestoCVNextUITests/ScreenWalkUITests.swift`, run through the `ScreenWalk` test plan. The steps that
boot a simulator and set its status bar are shared with the store screenshots, in `Tools/Release/simulator.sh`, which
also holds the time limit of the watcher's `simctl` calls.

## Commands

```sh
# A walk: every piece, both text sizes (on a Mac with Xcode; the folder must hold no pictures yet)
Tools/ScreenWalk/walk.sh --output <walk>

# Some pieces again, into the same folder; the earlier try of each is kept beside it
Tools/ScreenWalk/walk.sh --output <walk> --pieces 04,09

# Check a walk: a light and a dark picture of every stop, each of the right appearance; writes <walk>/index.html
swift run -c release --package-path Tools/ScreenWalk screen-walk index <walk>

# Compare two walks; a second walk of the "before" commit masks what differs between two runs of the same code
swift run -c release --package-path Tools/ScreenWalk screen-walk compare <before>/png <after>/png \
    --noise <before, again>/png --out <diffs>

# The tests, on any computer
Tools/ScreenWalk/selftest.sh
swift test --package-path Tools/ScreenWalk
```

`walk.sh` exits 0 when every piece passed, 1 when a piece failed or did not run (each is named), and 2 when its
arguments are wrong or the Mac cannot run the walk. `screen-walk` exits 0 when the pictures are the same, 1 when a
picture changed, is missing or is wrong, and 2 on a usage error or a file it cannot read.
