# How pull requests are reviewed

Pull requests are reviewed by reviewer agents, language models that read the change and report findings. How much review a change gets depends on what it can break: an ordinary change gets one round, a change that touches money, security or personal data gets the full review, and a change to documents alone gets none, unless it changes the architecture. This document says how that works, so that anyone can see how a change was checked before it merged. The maintainer decides every merge.

## How much review

- **Ordinary change: one round.** One review of the whole change, covering only the dimensions it touches (security, concurrency, accessibility, code quality). Its findings are fixed, and a check of the fixes closes the round. No final gate.
- **Full review** for a change that touches payments, security (authentication, keys, encryption, file protection, network trust) or personal data (what is stored, sent or logged about a person), and for code ported from the validation prototype: dimension reviews, an adversarial round, then the final gate, as described under "Full review rounds".
- **Docs-only change:** no review round, except a change to `docs/architecture/` (an ADR, a rule, a module), which gets one round like an ordinary change, and a change to a security area (see below).
- **A change to a security area** gets at least the security dimension, whatever else its kind asks for (see "Security check before every merge").
- **When in doubt, the full review.** The pull request says which kind it got and why.

## Security check before every merge

No check can make a change 100% secure: a check finds only the kinds of mistake it was built for, and a reviewer can miss one. What this repository guarantees before a pull request merges is narrower, and anyone can verify it.

1. **The automatic checks passed on the exact commit that merges.** The Linux check (`Tools/check-linux.sh`, the status `Linux (local) · CI`) runs, among the others:
   - the secret scan of every tracked file, and gitleaks over the whole history with the rules each push is scanned with ([ADR 0041](../architecture/adr/0041-keep-secrets-out-of-the-repository.md), [ADR 0042](../architecture/adr/0042-scan-each-push-with-gitleaks.md));
   - the architecture check, which keeps the content of a CV out of the log ([ADR 0030](../architecture/adr/0030-log-through-one-interface-that-carries-no-cv-content.md)) and every swallowed error and escape hatch in sight;
   - the dependency check (`DependencyPinsTests`): the app depends on no package from outside the repository, and the developer tools only on the packages that check lists, each at one revision in a `Package.resolved` of the repository;
   - the workflow check (`WorkflowPinsTests`): every GitHub action pinned to a commit, a read-only token at the top of every workflow (a job that needs more says so itself), and only the events that run no secret on what a fork controls;
   - the area check (`SecurityAreasTests`): every pattern of the list below matches a file, and every manifest, workflow, hook and checker file is in an area.

   Before that, on the maintainer's computer, the commit hook scans what is staged, and the push hook scans what a push would send ([CONTRIBUTING.md](../../CONTRIBUTING.md)).
2. **A change to a security area had a security review, and the pull request records it.**
   - **The areas** are listed in [security-areas.txt](security-areas.txt): files from outside and the files the app stores, what leaves the app, the web view that prints a CV, the log and the records, text given to a language model, payments, what the app may do and what it declares, dependencies, the workflows and hooks, the checks that guard these areas (secrets, dependencies, workflows, logs, the privacy declarations of a release, the toolchain, the architecture checker), the release scripts, and these rules.
   - **The review:** a pull request that changes one of those paths gets at least a review of the security dimension, by a reviewer that did not write the change, and the full review when it changes what is stored, sent or logged about a person, a payment, or a guard.
   - **The record:** its description holds a line that starts with `Security review:` and says what was checked and with what verdict, outside any code block or comment; a placeholder such as "none", "pending" or the `<…>` template is no review.
   - **The refusal:** the maintainer's merge step refuses a pull request that changes such a path without that line. It reads the list from `main`, so a pull request cannot take its own paths out of it, and it refuses every merge while `main` has no list or an empty one. It takes the changed paths both from GitHub and from git itself.
3. **No private word in the text of the change.** The maintainer's merge step also scans the change as text (every added line and every changed file name), its commit messages and their author lines, and the pull request's branch name, title and description, for words the repository must never hold, such as personal data and the names of private machines. That list is kept outside the repository, because it is personal data itself.

What is not guaranteed: a defect of a kind no check looks for and the reviewer missed, a vulnerability in iOS or in Apple's frameworks, a secret of a shape no rule knows, and a private word inside a file stored compressed or encoded (the text of a PDF, an archive, base64, a picture), which the scan reads as bytes and does not unpack. Whoever finds one reports it as [SECURITY.md](../../SECURITY.md) says.

A new module that handles one of these areas joins the list in the pull request that adds it; `SecurityAreasTests` fails when a pattern of the list no longer matches any file.

## Full review rounds

- **Commit first.** A review reads commits, not the working tree.
- **The whole change is read twice at most:** by the first reviews and by the final gate. In between, each round reads only what changed since the last reviewed commit, recorded as `refs/reviewed/<branch>` in the local clone; the pull request lists the reviewed commits, so that the review can go on from another clone.
- **Dimension reviews come first,** only for the dimensions the change touches. An adversarial round, which challenges the approach and its assumptions, comes after them.
- **Rounds are batched.** Every finding of a round is dealt with before the next round starts.
- **A round that finds nothing blocking leads to the final gate,** a review of the whole change.
- **Three rounds on one kind of finding stop the loop, without asking the maintainer** (decision of 2026-12-02, confirmed 2026-12-10). The part of the change that passed review, the safe version, is merged. The rest goes to an issue that carries the counterexamples as tests. The pull request says so.
- **A real security blocker stays blocking.** A secret or data leak, or a bypass of a guard, is never shipped as a follow-up, whatever the round count.

## Reviewers

- **The one round of an ordinary change, dimension reviews and checks of fixes** use a mid-tier model.
- **The final gate** uses the strongest model available.
- **No priority tier:** reviews never run on a faster, costlier tier.

## Findings

- **Each finding is checked against the code before it is fixed.** A finding that does not apply is answered with the reason.
- **A defect is fixed with a test that fails without the fix** (R10), in a new commit; reviewed commits are never amended.
- **A finding left for later** becomes an issue, and the pull request links it. Its counterexamples are kept as tests.
- **Only open questions reach the maintainer:** a doubt the reviewers cannot settle from the code and the documents, such as a product choice.

## Code ported from the prototype

Code ported from the validation prototype (`Prototypes/ADRValidation/`) is new code. It gets the full review, the final gate included, in the pull request that ports it (see the migration strategy in [docs/architecture/README.md](../architecture/README.md)).

## What the pull request records

Which kind of review it got, the rounds that ran, their verdicts and the findings deferred to issues, and, for a change to a security area, the line `Security review:` with what was checked and the verdict. It names no coding assistant and no model, as for every file, commit and issue ([CONTRIBUTING.md](../../CONTRIBUTING.md#commits)): a round is "review round 3", the gate is "the final gate".
