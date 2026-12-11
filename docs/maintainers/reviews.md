# How pull requests are reviewed

Pull requests are reviewed by reviewer agents, language models that read the change and report findings. How much review a change gets depends on what it can break: an ordinary change gets one round, a change that touches money, security or personal data gets the full review, and a change to documents alone gets none, unless it changes the architecture. This document says how that works, so that anyone can see how a change was checked before it merged. The maintainer decides every merge.

## How much review

- **Ordinary change: one round.** One review of the whole change, covering only the dimensions it touches (security, concurrency, accessibility, code quality). Its findings are fixed, and a check of the fixes closes the round. No final gate.
- **Full review** for a change that touches payments, security (authentication, keys, encryption, file protection, network trust) or personal data (what is stored, sent or logged about a person), and for code ported from the validation prototype: dimension reviews, an adversarial round, then the final gate, as described under "Full review rounds".
- **Docs-only change:** no review round, except a change to `docs/architecture/` (an ADR, a rule, a module), which gets one round like an ordinary change.
- **When in doubt, the full review.** The pull request says which kind it got and why.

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

Which kind of review it got, the rounds that ran, their verdicts and the findings deferred to issues. It names no coding assistant and no model, as for every file, commit and issue ([CONTRIBUTING.md](../../CONTRIBUTING.md#commits)): a round is "review round 3", the gate is "the final gate".
