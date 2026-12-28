# Continuous integration

A pull request is checked by a script on a Linux machine, and `main` once a day by a maintainer's Mac; Xcode Cloud tests
and archives the releases ([Releasing with Xcode Cloud](release/xcode-cloud.md)). ADR 0024, ADR 0026 and ADR 0029 record why. The
repository holds:

| Path | What it does |
|---|---|
| `ci_scripts/ci_pre_xcodebuild.sh` | Before every action: runs `Tools/check-toolchain.sh`, which stops the build when the Swift of the workflow's Xcode is not the one `.swift-version` pins (ADR 0026). Before an archive: sets `MARKETING_VERSION` from the tag `v<version>` or the branch `release/<version>`. Any other ref keeps the project's version. A tag `v…` or branch `release/…` that does not name a version such as `1.2` or `1.2.3` fails the build. It edits only the CI checkout. The build number is Xcode Cloud's. |
| `ci_scripts/ci_post_xcodebuild.sh` | After an archive: runs `Tools/Release/check-archive.sh` (which also requires the archive's `MinimumOSVersion` to be 26.5 or later, and reads the archive's privacy manifest: a valid property list, equal to the source `PrestoCV/PrivacyInfo.xcprivacy`, with `NSPrivacyTracking` false and no tracking domain or collected data type) and, beside it, the two checks that keep a trade CV the owner did not approve out of a release (#873): the package tests of `TradeCVs`, whose `ApprovedListTests` hold every form of `TradeCVs/Sources/TradeCVsBundled/Forms` to the SHA-256 that `approved.json` lists for it (and whose `TokenKeyTests` require a text in every app language for each form's tokens), and whose `ApprovedBankTests` do the same for the files of the phrase bank in `Bank` beside it, and `Tools/Release/check-archive-trade-forms.sh`, which holds the archive's folders of forms and of the phrase bank's files (each found by its name and its `approved.json`, in the resource bundle `TradeCVs_TradeCVsBundled.bundle`) to the sources' folders, file by file and byte by byte, and passes an archive with no such folder only while the sources' one holds no file to ship; a failure of any of them stops the build before TestFlight. The tests of `Tools/SourceChecks` run that script on fixture archives. After `build-for-testing`: runs `Tools/check-toolchain.sh`, the package tests of `DiagnosticLogging`, `DiagnosticTrace`, `PrestoCVCore`, `CVPDFExporter` and `CVGeneratorAI`, the source checks of `Tools/SourceChecks` (among them the store listing: exactly six captions for each locale, the limits of the texts, the counts table, and the words `Tools/Release/store-listing-retired-words.json` retires; and the look: no look value outside `PrestoCVNext/DesignSystem`, and a list of pending exceptions, `docs/design/look-pending.json`, that may only shrink against the target branch), the architecture check and its self-test (which see the Apple-only branches of the package manifests), the self-test of `Tools/Release/check-archive.sh` (`Tools/Release/check-archive-selftest.sh`), the self-test of `Tools/Release/store-screenshots.sh` (`Tools/Release/store-screenshots-selftest.sh`, on fake tools), the self-test of the composer (`Tools/Release/compose-store-screenshots-selftest.sh`, on a Mac), the self-test of the screen walk's runner and watcher (`Tools/ScreenWalk/selftest.sh`, with the Mac's own bash 3.2 and BSD tools, which the Linux check does not have), `swift build` of `PrestoCVApp` and `CVPDFExporterExamples`, and `xcodebuild build` of the `PrestoCV` scheme for macOS, the app's platform that the test plans do not run. Every step runs and the script fails at the end. The steps that do not depend on each other run side by side, at most `CI_POST_XCODEBUILD_JOBS` at a time (6 when unset, 1 runs them one by one), each with its own log; the logs are printed in the order of the steps once all have ended, each under a header line with its seconds. The tests of `CVPDFExporter` are built beside the other steps and run alone once all of them have ended: its renderers print through WebKit against a wall-clock limit, and beside the other jobs its tests went from 150 s to 573 s and a print ran out of time. A stop from outside (SIGTERM, SIGINT or SIGHUP) ends the steps still running with what they started, kills what still runs 5 s later (only a process that still has the start time it had when it was stopped, so a pid that a new process took meanwhile is never hit), ignores further stops meanwhile, prints the logs (a step that had not started is not listed), and exits with 143, 130 or 129. The architecture check and its self-test are one job, in that order, because the self-test runs the checker that the check builds. The script names each failed step in a line `ci_post_xcodebuild: FAILED: <step>`, and ends with `ci_post_xcodebuild: <action> ran N steps, F failed`. The Test action of the Release workflow runs it, and so does the Mac check. Given `CI_PULL_REQUEST_TARGET_BRANCH`, the checker compares the baseline with `origin/<target branch>`; a checkout without that branch is compared with an empty baseline. In the same way the source checks refuse a `pendingLocales` list (the locales whose texts are still 1.0's) with a locale that the target branch's list lacks: the list may only shrink. The script gives them the target branch's ref in `PRESTOCV_TARGET_REF`, and they read the file with `git show`. A checkout without that ref compares the listing with an empty list, and fails the look's pending list with the command that fetches the ref; a target branch that has no such file is not compared; a run with no `PRESTOCV_TARGET_REF` compares nothing. `Tools/check-linux.sh` passes its base argument in the same variable, and stops before any check when that argument is not a commit, so a mistyped base never compares with nothing. The counts table of the listing is rewritten with `swift run --package-path Tools/SourceChecks store-listing-counts --write`. |
| `Tools/Gitleaks/` | The push scan ([ADR 0042](architecture/adr/0042-scan-each-push-with-gitleaks.md)): `check.sh` runs the self-test of the scan, then the scan of the whole history with gitleaks 8.30.1, pinned with its checksums in `pins`. `Tools/check-linux.sh` runs it, unless `PRESTOCV_SECRET_SCAN_JOB=separate`; the `linux` job of `ci.yml` sets that, because its container cannot download, and the job `secrets` (`ubuntu-24.04`) installs gitleaks with `install.sh` and runs `check.sh` over a full checkout. The pre-push hook runs `scan.sh --push` on the commits of each push ([CONTRIBUTING](../CONTRIBUTING.md#checks-before-each-push)). |
| `TestPlans/PrestoCV.xctestplan` | The scheme's default plan: `PrestoCVNextTests`, the exporter's simulator test targets, and `PrestoCVNextUITests` without `StoreScreenshotsUITests` and `ScreenWalkUITests`. |
| `TestPlans/CI.xctestplan` | The same without `PrestoCVNextUITests`, the app's UI tests, which take most of an hour. The Mac check runs them in a step of its own (below). |
| `TestPlans/StoreScreenshots.xctestplan` | Only `StoreScreenshotsUITests`, which captures the App Store screenshots. No workflow runs it: `Tools/Release/store-screenshots.sh` does, on a Mac ([Screenshots](release/store-listing.md#screenshots)). |
| `TestPlans/ScreenWalk.xctestplan` | Only `ScreenWalkUITests`, the screen walk. No workflow and no check runs it: `Tools/ScreenWalk/walk.sh` does, on a Mac, when someone asks for it (see "The screen walk" below). |
| `PrestoCV.xcodeproj/project.xcproj` | `DEVELOPMENT_TEAM`, in the project's build settings: the one place that holds the Team ID. |

Xcode Cloud finds the scripts because `ci_scripts/` is next to `PrestoCV.xcodeproj`. They need no setting in a workflow.

Both plans hold the four simulator test targets of the `CVPDFExporter` package, `CVDesignCatalogTests`, `CVDesignCatalogFileStoreTests`, `CVRenderingTests` and `CVRenderingWebKitSupportTests`: the native renderer contract on the simulator, so it runs in the same Test action on the iPhone and the iPad. They are the targets of the package's `ExporterTests` scheme, which stays for running them from the package. A new simulator test target of that package goes into the scheme and into both plans, and gets R16 in `Tools/ArchitectureCheck/rules.json`.

## Tests run without the repository

The Test action of the [Release workflow](release/xcode-cloud.md#release) runs in two steps, on different machines:

1. **The build host** has the repository. It runs `xcodebuild build-for-testing` with the plan, then `ci_scripts/ci_post_xcodebuild.sh`, so the package tests, the source checks and the architecture check run there.
2. **The test machines** have only what the build made: the `.xctestrun` file and the products. They run `xcodebuild test-without-building` on the iPhone and the iPad. The repository is not there, and neither is the build host's build folder.

So a test in a plan finds its files in a bundle, never through `#filePath` ([R16](architecture/rules.md#r16-tests-that-a-test-plan-runs-read-only-bundles)):

| What a test reads | Where it reads it |
|---|---|
| The example CVs and the other resources the app ships | The app bundle, through `Bundle(for:)` with a class of the app |
| A package's test resources, such as the markup contract page of `CVDesignCatalogTests` and the golden files of `CVRenderingTests` | `Bundle.module`, declared in the package's manifest |
| The string catalog's source, the Swift sources, the project file, the package manifests and the privacy manifest | Nowhere in a plan. `Tools/SourceChecks` checks them, on the build host and on the Linux job |

A test that read the source tree passed on a Mac, next to the sources, and failed on Xcode Cloud: that was #246. The architecture checker refuses `#filePath` and `#file` in every target that a plan runs, and a plan target without R16. The Mac check runs the tests next to the sources, so it cannot show this failure: the checker, which that check runs, and the Release workflow's Test action are what guard it.

## The Mac check

A maintainer's Mac checks the app ([ADR 0029](architecture/adr/0029-check-pull-requests-on-the-mac-mini.md), amended on 2026-12-03):
- **once a day on the tip of `main`:** the whole check below, with the UI tests, so that a defect only a Mac finds shows up on `main` within a day;
- **before each release,** on the tip of `main` that is tagged, when the daily run did not check that commit ([Cutting a release](release/xcode-cloud.md#cutting-a-release));
- **on a pull request:** when its author or the maintainer wants a change checked on the Mac before it merges, and on every pull request that changes code while the newest finished check of `main` is red (see "Merging" below).

The result is a GitHub commit status on the commit it checked, with the context `Mac mini · CI` (the separator is U+00B7, a middle dot). A script writes it; it lives with the maintainer's other tooling for that Mac, outside the repository, and does this:

1. On a pull request, it refuses, and writes no status, when the head commit does not contain the latest `origin/main`: bring `main` onto the branch locally first. On `main`, it checks the tip of `origin/main`.
2. It writes `pending` on that commit, then runs on the Mac:
   - the `CI` test plan on the iPhone 17 Pro and the iPad Pro 13-inch simulators of the newest iOS runtime, the two destinations the Test action had;
   - `ci_scripts/ci_post_xcodebuild.sh` of that commit, with `CI_XCODEBUILD_ACTION=build-for-testing` and `CI_PULL_REQUEST_TARGET_BRANCH=main`: the package tests, the source checks, the architecture check against the baseline of the latest `origin/main`, its self-test, the self-tests of the release scripts in `Tools/Release/` and of the screen walk's runner, with the check of the store listing against the `pendingLocales` of the latest `origin/main`, and the builds of `PrestoCVApp` and `CVPDFExporterExamples`. It is the checked commit's own script, so a step that a pull request adds runs in that pull request's check. The check therefore trusts the script: a pull request that changes `ci_scripts/`, or a check the script runs, changes what its own `success` proves, and the review of that change is what covers it, not the status;
   - once the `CI` plan has passed on both devices, `PrestoCVNextUITests` on the iPhone. On `main` they always run; on a pull request they are skipped when every file it changes is a Markdown file or lies in `docs/`, `Tools/`, `ci_scripts/` or `.github/`.
3. It writes `success` only when both device runs counted tests, the UI tests counted tests or were not needed, and the script ran its steps with none failing. A failing part gives `failure`, and its description names the part. A run that broke or was stopped gives `error`. A part that did not run never gives `success`.

The check does not run the tests without the repository (see above), nor the iOS 26.5 simulators. The tests do not depend on the iOS release, so it runs on the newest one. When a new release fails it, the platform changed under the app, and the fix goes in a pull request of its own; the failure is not noise to retry. The oldest release the app supports, iOS 26.5, runs on a Mac before each release, apart from the check.

## The screen walk

The screen walk takes a picture of every screen of the app, in light and in dark, on an iPhone and an iPad simulator, at the usual text size and at an accessibility size (#731). A walk of the commit before a change of the look and a walk of the change, compared picture by picture, show what the change moved. The walk is the UI test `PrestoCVNextUITests/ScreenWalkUITests.swift`, run through the `ScreenWalk` test plan by `Tools/ScreenWalk/walk.sh`; [`Tools/ScreenWalk/README.md`](../Tools/ScreenWalk/README.md) lists its files. Every person, employer and address in its pictures is invented: the walk uses only the fixtures of the UI tests.

It runs only when someone asks for it. No check of a pull request, no workflow and neither of the usual plans runs it: `TestPlans/PrestoCV.xctestplan` skips the class, `TestPlans/CI.xctestplan` runs no UI test, so the Mac check does not run it either, and a run of the class without its runner skips every test with a message that points here. What the checks run is the tests of its tools: `Tools/check-linux.sh` runs `swift test --package-path Tools/ScreenWalk` and `Tools/ScreenWalk/selftest.sh`, which tests the runner and the watcher with stand-ins for Xcode's tools, on every pull request; the Mac check runs the same self-test with the Mac's bash 3.2 and BSD tools, which read some scripts differently (bash 3.2 cannot read a `case` statement inside `$( )`).

### Before you start

- A Mac with Xcode 27.2, whose Swift is the one `.swift-version` pins.
- The iOS 26.5 simulator runtime and the device types iPhone 17 Pro and iPad Pro 13-inch (M5). `--ios`, `--iphone` and `--ipad` name others; two walks compare only when both used the same ones. `--iphone` and `--ipad` name two different types: the walk drives a simulator of each at once, and refuses one type for both.
- 10 GB free in the output folder, for the build and the pictures, and 10 GB in the home folder, where the simulators keep their data.
- The Mac left alone for the whole run: no other test run, no other use of the simulators and no second walk. The walk boots its two simulators side by side and switches their appearance at every stop, so anything else on the Mac can move a picture or keep a stop waiting past its limit. `walk.sh` does not refuse a second walk; on a Mac that other runs share, `--before-piece <command>` runs before each piece, and the piece runs only when the command succeeds (one that waits until the Mac is free, for example).

`walk.sh` checks Xcode, the runtime, the device types and the free disk, each with its own message, before it erases anything. It uses two simulators of its own, named `PrestoCV walk <device type> (iOS <version>)`: it makes them on the first run, erases them before each piece and touches no other simulator.

### Taking a walk

```sh
# Every piece at both text sizes, into a folder that holds no pictures yet
Tools/ScreenWalk/walk.sh --output <walk>

# Some pieces again, into the same folder: the earlier try of each is kept beside it
Tools/ScreenWalk/walk.sh --output <walk> --pieces 04,09

# One text size only
Tools/ScreenWalk/walk.sh --output <walk> --text-size usual
```

The walk runs in eleven fixed pieces (the list `PIECES` in `walk.sh`), each on simulators erased just before it, so that two walks taken in the same pieces compare picture by picture. It builds once, then runs each piece on the iPhone and the iPad at once, with a watcher for each device: at every stop the watcher sets the status bar to 9:41 on a fixed day, and shoots the simulator in light and in dark. `--whole` runs the whole class at once at each text size: it is quicker, but compare such a walk only with another walk taken whole. The header of `walk.sh` lists every option.

| In `<walk>` | What it is |
|---|---|
| `png/<stop>-<device>-light.png`, `png/<stop>-<device>-dark.png` | Every picture. `<device>` is `iphone` or `ipad`, and a stop at the accessibility size ends in `-ax`. |
| `stops-<device>.txt` | The stops the test took on that device, in the order of the pieces: the walk's own record of what it took. |
| `pieces/<nn>/` | Each piece's logs, result bundles, pictures and stops. An earlier try of the piece is kept as `pieces/<nn>-try-<time>/`. |
| `build/`, `build.log` | The build, which a later run into the same folder reuses: it compiles only what changed, though its build step still waits minutes for the simulators just erased. |

It prints a line for each piece, `piece <nn>: passed, <n> stops on the iPhone, <n> stops on the iPad, <n> pictures, <n> s`, or `piece <nn>: FAILED: …` with what failed and the log to read, and then `walk ended: …`. It exits with 0 when every piece ran and passed; 1 when a piece failed or did not run, or the build failed (it names each piece, and the command that takes them again: the same command with `--pieces`; after a failed `--whole` walk, the walk again into a new folder, or in pieces); 2 when the arguments are wrong, the pieces and the test methods differ, or the Mac cannot run the walk, all found before any simulator is erased. A piece fails when its tests fail, when a watcher fails, or when a stop has no picture. The watcher gives each `simctl` call 30 s: a call that runs out of time leaves its simulator lost, and the watcher answers that stop and every later one at once, without pictures, so that the piece fails in minutes instead of keeping the test waiting 90 s at each stop. A link in the folder that the test and the watchers share is refused, never followed, and fails its stop or its piece. The class fails a test on a runtime issue of a screen it walks (`RuntimeIssueFailingTestCase`): that is a bug of the app to file, not a stop to skip.

### Checking a walk and comparing two

```sh
# Every stop of stops-<device>.txt has a light and a dark picture, each of its appearance; writes <walk>/index.html
swift run -c release --package-path Tools/ScreenWalk screen-walk index <walk>

# Two walks, with the noise of a second walk of the "before" commit, and a diff picture for each change
swift run -c release --package-path Tools/ScreenWalk screen-walk compare <before>/png <after>/png \
    --noise <before-again>/png --out <diffs>
```

`index` prints a line for each problem: `MISSING <picture>` for a listed stop without it, `WRONG <picture>: …` for a dark picture whose top band, the status bar's, has a mean luminance over 60, or a light one under 120. Then `NOT LISTED <picture>` for a picture of no listed stop, which is not a failure, and the count, `checked <n> pictures of <n> stops: ipad <n>, iphone <n>`. It exits with 1 on a missing or wrong picture.

`compare` prints a line for each picture that is not the same, then the count of those that are:

| Line | What it means |
|---|---|
| `CHANGED <picture>: <n> pixels, <share> of the pixels, box (<left>, <top>, <right>, <bottom>)` | Pixels changed outside the noise; the box holds them all, in the picture's own pixels. A note may follow: `unstable stop` (the two "before" walks differ there as well), `no noise picture`, or the other size of the noise picture. When the size changed, the line is `CHANGED <picture>: size <w>x<h> -> <w>x<h>`. |
| `NOISE ONLY <picture>: the two before walks differ in <n> pixels` | Every changed pixel is where the two "before" walks differ, or within 2 px of such a pixel. |
| `MISSING <picture>` | In "before" and not in "after". |
| `ONLY AFTER <picture>` | In "after" only: a new stop. It is not a failure. |
| `same <n>` | The pictures with no change. |

It exits with 0 when no picture changed or is missing, 1 when one did, and 2 on a wrong use or a file it cannot read: it reads PNG pictures of 8-bit RGB or RGBA, not interlaced, and the message names the file. With `--out`, a folder of its own, each changed picture of one size gets `<name>.diff.png` there: the "after" picture faded towards white, with the changed pixels in red.

A pixel changed when its red, green or blue differs, by any amount; alpha is not compared. The tool the walk had before it came into the repository rounded the difference to a grey level, so it missed a change of one level in red or in blue alone, and its counts are a little lower than this tool's for the same pictures.

### Noise and a second walk of the base

Two walks of one commit do not give equal pictures: the glass of bar buttons and menus differs in a few pixels (under 0.2% of a picture), and the iPad's glass sidebar by up to 3%; the caret blinks, and a scroll can stop a few points away. Measured on 2026-12-10, before the walk came into the repository, two walks of one commit differed in 73 of their 274 pictures by this tool's rule (71 by the older rounded one). So a comparison takes a second walk of the "before" commit, in the same pieces, and gives it with `--noise`: the pixels where the two "before" walks differ, and those up to 2 px from them, are masked before "before" and "after" are compared, and a picture equal to its twin in the second walk is the same. A missing twin, or one of another size, is said on the picture's line, never skipped.

The pictures stay outside the repository. A pull request that changes the look shows the `CHANGED` lines with their diff pictures, and says how many pictures were `NOISE ONLY`.

### Stops that may still move

Before the walk came into the repository, four iPad stops stopped a few points higher or lower from one walk to the next, 3 to 7% of their pixels: `03b-editor-scroll-06`, `03f-editor-keyboard`, `04g-entry-language-level-menu` and `05b-export-lower-01`. The walk now drags each from an element's own frame to a fixed height. The first two walks of one commit in the repository (18 December 2026) gave 282 of 648 pictures equal and 243 more under 0.1% of their pixels, and these stops still ended a few points apart, in both appearances (#823 is to make them land at the same place):

- `03b-editor-scroll-01`: 9 points on the iPhone at both text sizes (13% of the pixels), 3 to 3.5 points on the iPad (5 to 14%);
- on the iPad at the usual text size, 3.5 to 4 points: `03d-editor-editrows-higher` (3 to 4%), `03e-editor-skill-level-menu` (4 to 5%), `03f-editor-keyboard` (6 to 10%) and `04g-entry-language-level-menu` (7 to 8%);
- on the iPad at the large text size: `03b-editor-scroll-05`, 6 points (9%), `05b-export-lower-01`, 3.5 points (2.5%), and `05g-system-share-sheet`, 3 points (4 to 5%).

`03b-editor-scroll-06` no longer moves. Some pictures also change with nothing moved: the iPad's glass sidebar at every editor stop (up to 3%: its background, and the text on it, follow what lies behind it), the dimmed list behind a sheet on the iPad (0.4%), and the Dynamic Island, shown at three iPhone stops in one walk only (1.25%). The noise walk masks all of these, so a comparison sees no change inside them.

### How long it takes

Measured on the first walks in the repository, on 18 December 2026 on a Mac mini, with iOS 26.5, each piece taken in a run of its own (`--pieces <nn>`, one after the other, so that other runs could use the Mac between them):

- A walk of every piece at both text sizes took 2 h 20 min (8,392 s), and 2 h 17 min (8,212 s) the second time. A piece took 679 to 862 s (11 to 14.5 minutes), and no piece was the shortest or the longest in both walks.
- Each run of a piece spent about 75 s erasing and booting the two simulators, 3 to 5.5 minutes in its build step, and 6 to 8.5 minutes in its tests. After the first piece the build compiles nothing: its minutes are xcodebuild waiting for the simulators just erased (the same build took 18 s with the simulator shut down). Building before the erase does not save them, because the tests then wait as long: a runner changed that way took 667 s for piece 03 and 774 s for piece 10, against 685 s and 761 s.
- The walk stops 324 times: on the iPhone 83 times at the usual text size and 91 at the large one, on the iPad 73 and 77 times (a large text needs more scroll stops). That makes 648 pictures, each stop in light and in dark.

Before the walk came into the repository it took about 25 minutes at the usual text size, and 25 more at the large one. The tools are quick: on a Linux computer, the release build of `screen-walk` took 5 s, `compare` of two walks of 274 pictures 12 s with diff pictures and 7 s without, and `index` of a walk of 274 pictures 8.5 s. `Tools/ScreenWalk/selftest.sh` takes about 105 s, 11 s of them a slow build on purpose: its signal cases wait for the walk's tests however long the walk takes to reach them, as on a loaded machine.

## Merging

A pull request merges when:
- its branch contains the latest `main`;
- `Linux (local) · CI` and `Android (local) · CI` are green on that exact head commit. A script run on a Linux computer, outside the repository, runs the steps of the `CI` GitHub workflow's two jobs (`Linux · architecture check`, `Android · build of the portable targets`) on the head and writes them. The workflow itself runs only when started by hand, so that the repository stays on GitHub's free plan; when it runs, the local status of each job decides, not the job's own check;
- `Mac mini · CI`, when the head has it, is green. It is not required, but a red or unfinished check of the head is not ignored;
- while the newest finished check of `main` (the newest commit of `main` whose `Mac mini · CI` is no longer pending) is red, or cannot be read, `Mac mini · CI` is green on the head of a pull request that changes code. Fixing `main` is the next work, and the fix shows on the Mac that it fixes it. A pull request whose changed files are all in `docs/` or match `*.md` is not held back.

A push moves the head, so the status of an earlier commit counts for nothing. The old status `PrestoCV | Pull Request` of the disabled Xcode Cloud workflow is ignored, red or green. The merge step reads the statuses of the head commit and of `main`, and refuses to merge when the rule does not hold: the repository's plan has no rulesets and no branch protection, so GitHub enforces nothing here (see "Enforce the checks" below).

## Enforce the checks

The repository's plan has no rulesets and no branch protection, so GitHub lets a pull request merge whatever its checks say. The merge step is what enforces them: before it merges, it reads the statuses of the pull request's head commit and the newest finished check of `main`, and it refuses unless the rule in "Merging" holds. A check it cannot read counts as not green. When no commit among the newest 100 of `main` has a finished check, or the newest one is more than two days old, it merges by the rule above and says that the daily check is not running.

To merge a pull request, bring the latest `main` onto its branch locally (merge `origin/main` into it), resolve the conflicts, run the tests the change touches again on a Mac, push the branch, run the Linux check on that head (and the Mac check when the rule asks for it or the change calls for it), and merge when the statuses the rule needs are green. Neither check runs on Xcode Cloud, so a push to an open pull request spends no compute hours.

If the plan gains rulesets, add `Linux (local) · CI` and `Android (local) · CI` as required status checks of a ruleset on `main` (GitHub offers a status in the ruleset after it has been reported once). `Mac mini · CI` is not required on every pull request, so it stays out of the ruleset, and the merge step keeps the rest of the rule.

Check once that a failing test stops a merge: open a draft pull request that breaks one test, run the check on it, and confirm that it ends `failure` and that the merge step refuses. In the Release workflow, the Test action must show Required to pass in the workflow editor; then the archive is never distributed after a failed test.

## Reproducing a test build on a Mac

When the Test action fails while building, run the build it runs, on a Mac with Xcode 27, from the repository root:

```bash
xcodebuild build-for-testing -scheme PrestoCV -project PrestoCV.xcodeproj \
  -destination 'platform=iOS Simulator,id=<iPhone 17 Pro>' -destination 'platform=iOS Simulator,id=<iPad Pro 13-inch (M5)>' \
  -testPlan CI -derivedDataPath <empty directory> \
  CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES COMPILER_INDEX_STORE_ENABLE=NO
```

`xcrun simctl list devices available` gives the ids. Take the simulators of the latest iOS runtime, which the Release workflow and the Mac check use, and of iOS 26.5, the oldest the app supports; if a runtime has none of that model, create one with `xcrun simctl create "iPhone 17 Pro" "iPhone 17 Pro" <runtime id>`, the runtime id from `xcrun simctl list runtimes`. To run the tests as well, use `test` instead of `build-for-testing`: that runs them next to the sources, which the test machines do not have (see the next section).

| Argument | Why |
|---|---|
| `build-for-testing`, `-testPlan CI`, both destinations | They build what the Test action builds: the app, the plan's test bundles and every package target they use, for the iPhone and the iPad. |
| `-derivedDataPath` | An empty directory, as on Xcode Cloud, so nothing built earlier hides a failure. |
| `CODE_SIGN_IDENTITY=-`, `AD_HOC_CODE_SIGNING_ALLOWED=YES` | Ad hoc signing, as Xcode Cloud signs a test build, whatever the project's or the Mac's signing settings. |
| `COMPILER_INDEX_STORE_ENABLE=NO` | No index, as on Xcode Cloud. The build is faster. |

Ad hoc signing matters because it signs every bundle the plan builds: the app, the test bundles and the resource bundle of each package target, and `codesign` checks the layout of each one. The package tests cannot show a layout that `codesign` rejects in an iOS bundle ([R15](architecture/rules.md#r15-resource-bundles-have-a-layout-every-platform-can-sign)): on macOS, `swift test` makes deep bundles, with the resources under `Contents/Resources`, and on Linux nothing is signed. Only the signed iOS build shows it, as `CodeSign …/CVPDFExporter_CVRendering.bundle` followed by `bundle format unrecognized, invalid, or unsuitable` (#240). Xcode 27.1 also signs a simulator build ad hoc when the two settings are left out, so that build fails the same way; passing them keeps the build the same as Xcode Cloud's whatever the Mac's settings.

## Reproducing a test run on a Mac

When a test passes on a Mac and fails on Xcode Cloud, it may read something the test machines do not have. To run the tests as the test machines run them, build into a folder outside the checkout, then move the products and rename the checkout, so that neither the paths in `#filePath` nor the build folder are where they were:

```bash
xcodebuild build-for-testing -scheme PrestoCV -project PrestoCV.xcodeproj \
  -destination 'platform=iOS Simulator,id=<iPhone 17 Pro>' -destination 'platform=iOS Simulator,id=<iPad Pro 13-inch (M5)>' \
  -testPlan CI -derivedDataPath ../dd CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES COMPILER_INDEX_STORE_ENABLE=NO
mv ../dd/Build/Products ../products && cd .. && mv PrestoCV PrestoCV.away
xcodebuild test-without-building -xctestrun products/PrestoCV_CI_*.xctestrun \
  -destination 'platform=iOS Simulator,id=<iPhone 17 Pro>' -destination 'platform=iOS Simulator,id=<iPad Pro 13-inch (M5)>'
mv PrestoCV.away PrestoCV
```

Here the checkout is `PrestoCV`; use the name of yours.
