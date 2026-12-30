# Contributing to PrestoCV

This file says how to build and test PrestoCV, which rules a change follows, and what a pull request needs. The architecture is in [docs/architecture/](docs/architecture/README.md), and how pull requests are reviewed is in [docs/maintainers/reviews.md](docs/maintainers/reviews.md).

Taking part means following the [Code of Conduct](CODE_OF_CONDUCT.md). A vulnerability is never reported in an issue: see [SECURITY.md](SECURITY.md).

## Before you start

- **Open an issue first** for anything larger than a small fix, so that the approach is agreed before the work. The code is being migrated to a new architecture, and some areas are about to be replaced (see "Status" in the [README](README.md)).
- **New code goes into the new targets.** The legacy targets are exempt from the architecture checker until they are deleted ([ADR 0012](docs/architecture/adr/0012-legacy-targets-during-migration.md)). Version 1 ships them ([ADR 0022](docs/architecture/adr/0022-ship-legacy-app-as-v1.md)). From its submission until the app switches to the new stack, a change to them only fixes a bug of the published version, starting from a failing test, or keeps the app building; a new feature goes into the new targets ([ADR 0033](docs/architecture/adr/0033-change-the-legacy-app-only-to-fix-the-published-version.md)).

## Requirements

- Xcode 27.3, whose Swift is the one `.swift-version` pins, and the iOS 26.5 simulator. Xcode 27 reads the project in its JSON format (`PrestoCV.xcodeproj/project.xcproj`).
- On Linux, the Swift that `.swift-version` pins (6.4.4), the one that every CI job and Xcode Cloud build with ([ADR 0026](docs/architecture/adr/0026-keep-the-core-portable-to-android.md)). With [swiftly](https://www.swift.org/install/linux/), `swiftly install` in the repository installs it, and swiftly then picks it from that file. It builds and tests the new targets of the packages and runs the architecture checker and the source checks; the app and the legacy targets need macOS.
- On a computer set to a language other than English, Swift Build 6.4 cannot read the banner of the linker ([swiftlang/swift-build#1934](https://github.com/swiftlang/swift-build/issues/1934)): run `swift build` and `swift test` with `LC_ALL=C`, as the CI container does. `Tools/check-linux.sh` and the architecture check set it themselves.

## Building and testing

From the repository root:

```bash
xcodebuild -project PrestoCV.xcodeproj -scheme PrestoCV -configuration Debug build
xcodebuild test -project PrestoCV.xcodeproj -scheme PrestoCV -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5'
xcodebuild test -project PrestoCV.xcodeproj -scheme PrestoCV -testPlan CI -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5'
swift test --package-path DiagnosticLogging
swift test --package-path DiagnosticTrace
swift test --package-path PrestoCVCore
swift test --package-path CVPDFExporter
swift test --package-path CVGeneratorAI
swift test --package-path TradeCVs
swift test --package-path Tools/TradeCVTool
swift test --package-path Tools/PhraseBankTool
swift test --package-path Tools/ScreenWalk
swift test --package-path Tools/SourceChecks
swift build --package-path PrestoCVApp
swift build --package-path CVPDFExporterExamples
xcodebuild build -project PrestoCV.xcodeproj -scheme PrestoCV -destination 'generic/platform=iOS Simulator' -destination 'generic/platform=macOS'
Tools/ArchitectureCheck/check.sh
Tools/ArchitectureCheck/selftest.sh
Tools/check-linux.sh origin/main
```

- **The `PrestoCV` scheme** builds the app, for iOS and macOS, and has two test plans for its tests. `PrestoCV`, the default, runs every test: the app's unit tests, `PrestoCVNextTests`, hosted in the app, the exporter package's simulator tests, and `PrestoCVNextUITests`, the app's UI tests, but for the two classes that take pictures. `CI` leaves out `PrestoCVNextUITests`, which take most of an hour; the Mac check runs them in a step of their own. Two more plans take pictures, each only through its script on a Mac: `StoreScreenshots`, the App Store screenshots, and `ScreenWalk`, the screen walk ([docs/ci.md](docs/ci.md#the-screen-walk)).
- **`swift test --package-path`** tests a package in isolation. On Linux, run it for `DiagnosticLogging`, `DiagnosticTrace`, `PrestoCVCore`, `CVPDFExporter`, `CVGeneratorAI`, `TradeCVs`, `PrestoCVApp`, `Tools/TradeCVTool`, `Tools/PhraseBankTool`, `Tools/ScreenWalk` and `Tools/SourceChecks`: only the new targets exist there. `CVPDFExporterExamples`, the demos and the template viewer, builds on macOS only.
- **`Tools/check-linux.sh`** runs, on Linux, the Linux CI job's steps with the same script: the Swift against `.swift-version` (`Tools/check-toolchain.sh`, which the Mac check and Xcode Cloud run too), the architecture check against the baseline of the base ref you give, which may only shrink, its self-test, the self-test of the push scan and its scan of the whole history with gitleaks (`Tools/Gitleaks/check.sh`, [ADR 0042](docs/architecture/adr/0042-scan-each-push-with-gitleaks.md); skipped when `PRESTOCV_SECRET_SCAN_JOB=separate`, which the CI container sets because a job of its own runs it), the source checks, the build and tests of the new targets, and the tests of the screen walk's tools (`Tools/ScreenWalk` and its `selftest.sh`). It names each failed step and ends with a count.
- **`Tools/SourceChecks`** reads the repository, so it runs with `swift test`, not in the test plans. Besides the string catalog and the rules the views follow, it checks the documents: every tracked Markdown file is in English, the paths in the README's table exist and every top-level folder is in it, and the open-source files are there and linked. It also checks that no tracked file holds a secret, and that `.gitignore` ignores the secret files ([ADR 0041](docs/architecture/adr/0041-keep-secrets-out-of-the-repository.md)).
- **A change to navigation or to the exporter's integration** also runs the simulator tests, not only the package tests.

### Checks before each commit

The checks in `.githooks/pre-commit.d` run before each commit made with `git commit`: the architecture check, and the secret scan, which refuses a commit that adds a key, a certificate, a token or an environment file of the kinds [ADR 0041](docs/architecture/adr/0041-keep-secrets-out-of-the-repository.md) lists; a secret of another kind passes it, so the review still looks for one. To have git run them, once per clone, from the repository root:

```bash
hook="$(git rev-parse --git-path hooks)/pre-commit"
(set -C; cat > "$hook") <<'EOF' && chmod +x "$hook"
#!/usr/bin/env bash
# Runs each check in .githooks/pre-commit.d; one that fails, or cannot run, stops the commit.
for check in "$(git rev-parse --show-toplevel)"/.githooks/pre-commit.d/*; do
  [ -f "$check" ] || continue
  [ -x "$check" ] || { echo "$check is not executable: it did NOT run" >&2; exit 1; }
  "$check" || exit
done
EOF
```

- **An existing pre-commit hook** is left alone, and the shell says that it cannot overwrite it: add the loop to that hook instead.
- **Linked worktrees** share the hook of their clone, and each runs the checks of its own branch.
- **Without the hook,** run `Tools/SourceChecks/pre-commit.sh` after `git add`: it scans what is staged. The Linux check of each pull request scans every file anyway.

### Checks before each push

The checks in `.githooks/pre-push.d` run before each push made with `git push`. Today there is one, the push scan: [gitleaks](https://github.com/gitleaks/gitleaks), which knows the token shapes of many more providers than the commit scan does ([ADR 0042](docs/architecture/adr/0042-scan-each-push-with-gitleaks.md)). It reads every commit the push would send, with its message and the message of each annotated tag, so a commit made without the commit hook (a rebase, a cherry-pick, a merge) is checked too, before it leaves the machine. A push that would send a secret is refused; the message names the file, the line and the kind of secret, never the value. To have git run the checks, once per clone, from the repository root:

```bash
hook="$(git rev-parse --git-path hooks)/pre-push"
(set -C; cat > "$hook") <<'EOF' && chmod +x "$hook"
#!/usr/bin/env bash
# Runs each check in .githooks/pre-push.d; one that fails, or cannot run, stops the push.
# Git gives the hook the remote's name and URL, and the refs to push on standard input: read it once, give it to each check.
input="$(cat)"
for check in "$(git rev-parse --show-toplevel)"/.githooks/pre-push.d/*; do
  [ -f "$check" ] || continue
  [ -x "$check" ] || { echo "$check is not executable: it did NOT run" >&2; exit 1; }
  printf '%s\n' "$input" | "$check" "$@" || exit
done
EOF
```

- **gitleaks is missing, or is not version 8.30.1:** the push is refused, never let through, and the message says so. Install the pinned version, which `Tools/Gitleaks/install.sh` downloads and checks against the SHA-256 in `Tools/Gitleaks/pins`: `Tools/Gitleaks/install.sh "$HOME/.local/bin"`, with that folder on the `PATH`. Or set `PRESTOCV_GITLEAKS` to the program.
- **An existing pre-push hook** is left alone, and the shell says that it cannot overwrite it: add the loop to that hook instead.
- **Without the hook,** or to scan what a branch already holds, run `Tools/Gitleaks/scan.sh --history` from the repository root: it scans every commit with the rules the push uses. The Linux check of each pull request runs the same scan over the whole history.
- **Messages are scanned too:** the message of each commit the push sends and of each annotated tag in it (every commit and tag with `--history`) goes through the same rules. The refusal names `commit-<hash>` or `tag-<hash>` and the kind of secret, never the value. A secret that was already pushed in a message is revoked first, as in [ADR 0041](docs/architecture/adr/0041-keep-secrets-out-of-the-repository.md).
- **A finding is not hidden in the repository:** a `.gitleaksignore` file is refused, and a `gitleaks:allow` comment does not count. A secret that was pushed is revoked first, as in [ADR 0041](docs/architecture/adr/0041-keep-secrets-out-of-the-repository.md).
- **Linked worktrees** share the hook of their clone, and each runs the checks of its own branch.

## Architecture rules and the checker

The rules are strict, and a change that breaks one does not merge ([ADR 0006](docs/architecture/adr/0006-enforce-architecture-mechanically.md)).

- **The rules:** R1–R18 in [rules.md](docs/architecture/rules.md). Every target, its responsibility and the imports it may use are in [modules.md](docs/architecture/modules.md). Decisions are ADRs in [docs/architecture/adr/](docs/architecture/adr/README.md).
- **The checker:** `Tools/ArchitectureCheck/check.sh` must report 0 findings. Its first build takes a few minutes, because it compiles SwiftSyntax. [Its README](Tools/ArchitectureCheck/README.md) explains its options; it runs before each commit as described in [Checks before each commit](#checks-before-each-commit).
- **Violations:** a temporary one is a baseline entry, and the baseline may only shrink. A permanent one is an exception in `Tools/ArchitectureCheck/rules.json` that cites an ADR.
- **A new target, or a new dependency between targets,** updates `docs/architecture/modules.md` and `Tools/ArchitectureCheck/rules.json` in the same pull request.
- **Ownership:** changes to `docs/architecture/` and `Tools/ArchitectureCheck/` need a code owner's review (`.github/CODEOWNERS`). GitHub asks the same owner for a review of `docs/design/look-exceptions.json`, the permanent exceptions of the look; a pull request that adds or changes an entry there says so in the first lines of its text.

## Code

- **Swift 6** language mode with complete concurrency checking (R9). Four-space indentation, `UpperCamelCase` for types, `lowerCamelCase` for methods, properties and test doubles.
- **Views render, view models present, neither decides** (R5). Business rules live in the domain or application layer of their context, never in a view.
- **Structure:** group related declarations with `// MARK:` sections, and keep previews next to their views under `#if DEBUG`. A preview is allowed and is never a user of a role or a component: a user is a line of the app outside previews, tests and Debug-only code. The checks read a preview like any other code of its file: a preview shows screens and components only.
- **The look:** a screen writes no font, colour, symbol name, look number, animation or surface. It uses the roles and components of `PrestoCVNext/DesignSystem`; start from [docs/design/design-system.md](docs/design/design-system.md). The Linux checks fail a look value in a screen ([ADR 0044](docs/architecture/adr/0044-keep-the-look-in-one-folder-of-named-roles-and-shared-components.md)); the design document says which parts review still holds.
- **Rows and buttons:** In a page you write no system control: a row, a button, a switch, a menu and a field come from the folder. You write Button only in a bar, a menu, a swipe action or a dialog. Before any interface work read the chapter [Use a component, never build one in a screen](docs/design/design-system.md#use-a-component-never-build-one-in-a-screen): it says what to use, and how to add what is missing.
- **User-facing text** is in the string catalog `PrestoCVNext/Resources/Localizable.xcstrings`, in English, German, Spanish, French, Italian and Portuguese. Spanish and Portuguese have two texts each: `es` for Latin America and `es-ES` for Spain, `pt` for Brazil and `pt-PT` for Portugal; a check fails on a key that lacks one. Keys use dot-separated feature scopes. `Tools/Localization/l10n_manager.py`, run from the repository root, adds, reads, lists, checks and updates them. A pull request says whether it changes any text.

## Tests

- **A pull request that changes code includes tests for the change.** A bug fix starts with a test that fails without the fix (R10). A change to a core model adds its regression tests first.
- **Style:** Swift Testing, with descriptive names in the existing style (`@Test("createFirstCV succeeds and updates state")`), lightweight spies, and `#expect`.
- **Hermetic:** tests use temporary directories and injected time and identifiers. They never touch the user's home, the real Application Support or `Bundle.main`.
- **Test data** uses invented people and reserved domains such as `example.com`. It never holds a real person's data, a credential or a key.

## Commits

- **The summary** is short and imperative, such as `Restore delete confirmation for CVs`. The body gives the context and any follow-up.
- **Issues:** reference them in the body, as in `Refs #123`.
- **No tool traces:** files, commit messages, pull requests and issues do not name the coding assistants or models used to write or review code, and commits carry no attribution trailers for them. Build, test and architecture tools are named as usual.
- **No secrets:** no credentials, keys or personal data, anywhere in the repository, an issue or a pull request. A configuration names a secret as `secret://<name>` and never holds its value ([ADR 0041](docs/architecture/adr/0041-keep-secrets-out-of-the-repository.md)).

## Pull requests

- **The description** gives the purpose, screenshots for a change the user can see, the validation (the tests run and the simulator device), and the impact on localization.
- **A change of the look** takes the screen walk before and after it, with a second walk of the base for the noise, and shows in the description the pictures that changed: the `CHANGED` lines of `screen-walk compare` and their diff pictures ([docs/ci.md, "The screen walk"](docs/ci.md#the-screen-walk)).
- **Before opening one,** run the full test suite and the architecture check. Report any flaky test or simulator prerequisite in the description.
- **Documentation** is part of the change. A pull request that changes behaviour, a command or a path updates the documents that describe it, in the same pull request, and in English.
- **CI** runs on every pull request: on Linux (`Tools/check-linux.sh`: the Swift against `.swift-version`, the architecture check with its self-test, the source checks, the packages' new targets and the tests of the screen walk's tools; and the new targets' build for Android), through a script run on a Linux computer, outside the repository, that writes the commit statuses `Linux (local) · CI` and `Android (local) · CI` (the GitHub Actions workflow with the same two jobs runs only when started by hand, so that the repository stays on GitHub's free plan). The Mac check (the `CI` test plan on an iPhone and an iPad simulator, the package tests and builds, the source checks, the architecture check and the self-tests of the release scripts in `Tools/Release/`, then `PrestoCVNextUITests` on the iPhone) runs on a maintainer's Mac once a day on `main`, before each release, and on a pull request when its author or the maintainer chooses ([ADR 0029](docs/architecture/adr/0029-check-pull-requests-on-the-mac-mini.md), amended 2026-12-03). Xcode Cloud checks no pull request; it builds the releases. [docs/ci.md](docs/ci.md) describes the checks.
- **Merging:** a pull request merges when its branch contains the latest `main` and `Linux (local) · CI` and `Android (local) · CI` are green on its head. `Mac mini · CI` is not required, but a head that has it merges only when it is green. While the newest finished Mac check of `main` is red, or cannot be read, a pull request that changes code also needs `Mac mini · CI` green on its head: fixing `main` comes first.
- **Reviews** follow what a change can break, as [docs/maintainers/reviews.md](docs/maintainers/reviews.md) says: one round for an ordinary change, the full review for payments, security, personal data and code ported from the prototype. The maintainer decides the merge.

## Licence

Contributions are licensed under the [Apache License 2.0](LICENSE), as section 5 of the License says; there is no separate agreement to sign. The name "PrestoCV" and the app icon are not licensed under it (see [NOTICE](NOTICE)).
