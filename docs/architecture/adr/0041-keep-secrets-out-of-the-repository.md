# 0041. Keep secrets out of the repository

- **Status:** Accepted
- **Date:** 2026-12-01
- **Related:** issues #596 (this decision), #132 (where the server runs, what it keeps and what it may spend); [ADR 0006](0006-enforce-architecture-mechanically.md); [CONTRIBUTING](../../../CONTRIBUTING.md) ("No secrets"); [SECURITY](../../../SECURITY.md)

## Context

- **The repository is public.** Anything committed to it, and anything written in an issue, a pull request or a commit message, can be read by anyone. A value removed later stays in clones, forks and caches: rewriting the history does not unpublish it.
- **The project has secrets.** The App Store Connect API key used by the release tools, the distribution signing key with its certificate and profile, the passwords of the keychains that hold them, and the tokens of the services the maintainer works with. The server planned in #132 adds the keys of the model providers and of push notifications. Today they all live on the maintainer's machines, outside the repository.
- **What guards the repository today:**
  - GitHub's secret scanning and push protection refuse a push that holds the token of a provider GitHub supports. They look for token shapes, so a key file, a certificate or an environment file can pass, and they run at push time, when the commit is already in the local history.
  - [CONTRIBUTING](../../../CONTRIBUTING.md) says that the repository holds no credentials, keys or personal data, and that test data holds no credential or key. Nothing checks it.
- **The server's plan** (#132): its secrets go in a secret manager, one set per environment, each readable only by the service that needs it, and no long-lived key goes in GitHub. Its configuration will live in this repository.
- **How Signal's server keeps a public configuration** (Signal-Server, on GitHub): its sample configuration names every secret field by a reference, `secret://<name>`, instead of a value. A separate secrets bundle, kept outside the repository, gives each name its value. The repository holds a sample bundle with placeholder values, so the configuration is complete and can be read and tested with no real secret.

## Decision

- **No secret value goes into the repository, an issue, a pull request or a commit message,** on any branch, in any file: code, tests, documents and tools alike. A secret is any value that gives access: a key, a token, a password, a private key with its certificate, a provisioning profile, a keychain.
- **The app carries no secret.** Anyone who has the app can read what it ships, so a key the app would need stays on the server (#132).
- **A configuration names a secret, it never holds one.** Following Signal's server, a configuration file in the repository, for the server or for a tool, refers to each secret as `secret://<name>`. At deploy or run time a resolver reads the value from the secret manager, or from a bundle outside the repository. The repository keeps a sample bundle with placeholder values. The loader refuses a secret field that holds a value instead of a reference, so a value pasted into the configuration fails before it ships. This applies from the first configuration that needs a secret, the server of #132: nothing in the repository needs one today.
- **The values live outside every checkout:** in the secret manager for the server, and on the maintainer's machines for the release tools, in files readable only by their owner. A CI job that needs a secret gets it from the CI's own secret store.
- **Every commit made with `git commit` is checked before it is made.** The pre-commit hook runs `secret-scan --staged`, built from `Tools/SourceChecks`. It reads what the commit will hold, from git's index, not the working tree, and refuses the commit when:
  - a file is a secret by its kind: a key, certificate, keystore, keychain or provisioning profile file, an environment file (`.env`, `.env.<name>`, `<name>.env`) other than `.env.example` and `.env.sample`, an SSH private key, a `.netrc` or `_netrc`. The name is read in any case, because the file systems of macOS and Windows open `.ENV` as `.env`;
  - a file holds a value in the shape of a secret: a private key block, a GitHub, AWS, Google API or Slack token, a JSON Web Token, a Google Cloud service account key, an `sk-` key. The contents are read as UTF-8, and once more without their zero bytes, so a value saved as UTF-16 or UTF-32 text is found too.

  It names the file and the kind of secret, never the value. When it cannot read the index, it refuses the commit and says that the check did not run. git does not run the pre-commit hook for the commits that other commands make, such as `git cherry-pick`, `git rebase`, `git am` or a `git merge` without conflicts: the check of the whole repository, below, covers what they bring.
- **The whole repository is checked too.** A source check runs the same rules on every tracked file, in `Tools/check-linux.sh` and on every pull request, so a commit made without the hook fails before it merges. Another one keeps `.gitignore` ignoring the secret files and none of the ordinary ones.
- **Tests build their sample secrets from pieces,** so no line of the repository is itself a secret and the repository check stays at zero findings.

## Consequences

- **A leaked secret is revoked first, then removed.** Its owner revokes or rotates it at its provider: the maintainer, for the Apple keys and certificates. Only then does the value leave the files, because the published copies keep it whatever the history says.
- **The lists are closed: the rules know only the kinds and shapes they name.** Anything else passes the hook, for example an `.npmrc` with a registry token, a PuTTY `.ppk` key, a key exported as `.asc` or `.gpg`, a token of a provider not listed, or a token split across two lines. GitHub's push protection, the review and the rule above remain. When the project starts using a new kind of secret, its rule and a sample come in the same pull request.
- **The hook needs a Swift toolchain,** as the architecture check does. It uses Foundation only: no new dependency.
- **git runs the checks of `.githooks/pre-commit.d` only once a clone has a hook that calls them;** [CONTRIBUTING](../../../CONTRIBUTING.md#checks-before-each-commit) gives one. A checkout without it runs `Tools/SourceChecks/pre-commit.sh` by hand after `git add`, and the repository check still runs on the pull request.
- **GitHub's scanning for non-provider patterns and its validity checks are not available to this repository.** GitHub offers them only to repositories owned by an organization on GitHub Team with Secret Protection; this one is a personal repository on the free plan. Its GitHub checks are secret scanning and push protection, both on.

## Alternatives considered

- **An outside scanner now** (gitleaks, trufflehog). It knows many more providers, but it is a new dependency to download, pin and verify on every machine and in CI. The project's own rules cover the secrets it has; an outside scanner can join them later, with its own decision.
- **An environment file in the repository,** with the values, or committed once and then ignored. The values reach the history with the first commit, and an ignored file is one `git add -f` away. Only a sample with placeholders is allowed.
- **Encrypted secrets in the repository** (git-crypt, sops). The values would stay public in encrypted form for good, safe only while the key is, and a new key does not protect the copies already published. A secret manager keeps them out of the history.
- **GitHub's push protection alone.** It looks for the token shapes of the providers it supports, not for key files or environment files, and it runs at push time, after the commit is in the local history.
