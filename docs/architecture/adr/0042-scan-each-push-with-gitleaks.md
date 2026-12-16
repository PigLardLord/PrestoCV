# 0042. Scan each push with gitleaks

- **Status:** Proposed
- **Date:** 2026-12-01
- **Related:** issues #604 (this decision), #438 (the CI container cannot download); [ADR 0041](0041-keep-secrets-out-of-the-repository.md); [CONTRIBUTING](../../../CONTRIBUTING.md#checks-before-each-push)

## Context

- **The repository is public,** so a secret that reaches it can be read by anyone and stays in clones and forks ([ADR 0041](0041-keep-secrets-out-of-the-repository.md)).
- **The commit scan of ADR 0041 is narrow in two ways.** It knows only the kinds and shapes the project lists, and it runs only on commits made with `git commit` by a clone that has the hook. A rebase, a cherry-pick, an `am` or a merge without conflicts make commits that git does not pass through the pre-commit hook. Its own pull request check scans every tracked file, but only after the push.
- **ADR 0041 left an outside scanner for "a later step, with its own decision".** The maintainer answered "gitleaks too, before each push?" with yes, before each push.
- **gitleaks** is an open-source scanner with rules for the token shapes of many providers. It reads the commits of a repository, so it can check exactly the commits a push would send. Its behaviour was probed on 8.30.1: it exits 0 when its own `git` call fails and only logs an error line; it loads a repository's `.gitleaksignore` whatever it is told; an inline `gitleaks:allow` comment hides a finding unless told not to; and its configuration can come from a flag, two environment variables or a repository file.
- **The Linux CI job runs in a container that cannot download** (#438), and the workflow runs only when started by hand.

## Decision

- **gitleaks 8.30.1 is the pinned scanner.** `Tools/Gitleaks/pins` holds the version and the SHA-256 of each build's tarball. `Tools/Gitleaks/install.sh <folder>` downloads the tarball of the machine, refuses it unless its checksum is the pinned one, and unpacks `gitleaks`. A bump of the version changes the pins in a pull request of its own.
- **The rules are gitleaks' own,** `Tools/Gitleaks/gitleaks.toml` with `useDefault = true`. A rule of the project's own comes in a pull request with a sample.
- **Each push is scanned before it leaves.** The pre-push drop-in `.githooks/pre-push.d/gitleaks` runs `Tools/Gitleaks/scan.sh --push <remote>` on git's pre-push lines. It scans the commits the push sends: `<remote sha>..<local sha>` for an existing branch; everything not already on the remote (`<local sha> --not --remotes=<remote>`) for a new branch or a remote commit this clone lacks; nothing for a deletion. A finding refuses the push; the message gives `<file>:<line> <rule> <commit>` for each, never the value.
- **`scan.sh` cannot be weakened from outside, and a check that cannot run does not pass.** Exit 0 is clean, 1 findings, 2 cannot run. It exits 2 when gitleaks is missing or is not the pinned version (with how to install it), when the repository holds a `.gitleaksignore`, when a commit hash or the remote name is malformed, when it is outside a repository, when gitleaks logs an error or exits with any status but clean or findings. It starts gitleaks with the project's configuration whatever the environment or the repository says, with `GITLEAKS_` variables removed, an empty ignore folder, `--ignore-gitleaks-allow`, `--redact=100` and a report template that prints no secret, no match and no context.
- **The whole history is scanned on every pull request check.** `Tools/Gitleaks/check.sh` runs the self-test of `scan.sh`, `install.sh` and the drop-in, then `scan.sh --history`. `Tools/check-linux.sh` runs it, and the CI workflow gets a job `secrets` on `ubuntu-24.04` that installs the pinned gitleaks and runs it over a full checkout. The `linux` job sets `PRESTOCV_SECRET_SCAN_JOB=separate`, so `check-linux.sh` skips the step there and says so. The workflow stays `workflow_dispatch` only: the job `secrets` runs when someone starts the workflow by hand, and the pull-request check that always runs is the local Linux one, through `Tools/check-linux.sh`, which includes this scan. The job's checkout is the pinned `actions/checkout` commit (tag v4.4.0) with `persist-credentials: false`.
- **Merge commits are read.** Every range is scanned with `git log --diff-merges=separate`, so a secret that only a merge's resolution adds is found; without it git shows no diff for a merge. The scan sets its own `git log` options (`--no-color --root --diff-merges=separate --text --no-textconv`), so local color, root, merge-diff and attribute settings do not change what it sees. `--history` refuses a shallow clone, and a push line that names a tree or a blob is refused: only a commit, or an annotated tag of one, is scanned. The last pre-push line is read even when it has no line break.
- **Messages are scanned too.** gitleaks reads file changes only, so `scan.sh` writes the message of each commit of the same ranges, and of each annotated tag in the push (every commit and tag with `--history`), to one file each in a temporary folder, `commit-<hash>` or `tag-<hash>`, and runs `gitleaks dir` on it with the same configuration, `--redact=100` and report template. A finding names the object and the rule, `commit-<hash>:<line> <rule>`, never the value. The text comes from `git cat-file commit` or `git cat-file tag` with the header cut off, so no local git setting changes it; a git command that fails there exits 2. A lightweight tag has no message, and a deletion sends none.
- **The self-test holds each guard.** Each guard of `scan.sh` has a case that fails when the guard is removed. Its sample secret is built from pieces at run time, so the repository stays at zero findings.

## Consequences

- **A push needs gitleaks 8.30.1 on the machine.** Without it the push is refused with the installation command, so a missing tool is noticed, not skipped. A push to a remote given by URL, not by name, is refused too: the remote name must be a plain name.
- **A false positive cannot be waved through in the repository:** `.gitleaksignore` is refused and `gitleaks:allow` is ignored. It is handled by changing the content, or, if the finding is real, by revoking the secret first (ADR 0041).
- **git runs the hook only once a clone installs it** ([CONTRIBUTING](../../../CONTRIBUTING.md#checks-before-each-push) gives it), and runs none in a linked worktree today; this decision does not change that. The scan of the whole history on the pull request check remains the net.
- **The scan sees only what git has.** A secret split across lines, encoded, or in a kind gitleaks has no rule for passes it; ADR 0041's lists, GitHub's push protection and the review remain.
- **A new dependency:** one pinned binary, checked by checksum, in a tool folder; the app and its packages do not use it.
- **Known limit: the scan trusts the tree it is in.** It uses `scan.sh`, `gitleaks.toml` and `pins` of the branch being pushed, so a branch that weakens them is scanned with the weakened files. A change under `Tools/Gitleaks/` needs a careful review.

## Alternatives considered

- **gitleaks as a pre-commit check.** It would read the staged files only, and miss what rebases, cherry-picks and merges bring; ADR 0041's hook covers the commit.
- **Scanning the whole history on each push.** It grows with the history and reports old, already-published findings on every push; the commits of the push are what the push can still keep back.
- **A repository `.gitleaksignore` or inline allow comments for false positives.** They would let a secret pass with one line in the same change; the guard must not be editable by the change it checks.
- **Installing gitleaks through a package manager.** Each machine would run a different version, and the rules change from one version to the next; a pinned, checksummed binary is the same everywhere.
- **trufflehog.** It verifies a token by calling the provider with it, which sends a candidate secret over the network.
