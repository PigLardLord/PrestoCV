# 0046. Update the trade CVs from the project's site between releases

- **Status:** Proposed
- **Date:** 2026-12-20
- **Related:** issue #868 (this decision, in 1.2), #866 and its pull request #867 (the bundled forms, the approved list and the token-key check, which become the baseline), #230 (the same pattern for the skill packs), #507 (the trade CVs), #718 and #719 (the coach), #132 (the planned server); [ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md) (completed by this one), [ADR 0041](0041-keep-secrets-out-of-the-repository.md), [ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md), [ADR 0043](0043-keep-a-bounded-record-of-the-log-for-support.md), [ADR 0039](0039-keep-long-work-off-the-main-actor.md), [ADR 0026](0026-keep-the-core-portable-to-android.md), [ADR 0002](0002-cvpdfexporter-standalone-and-portable.md); [R3](../rules.md#r3-ports-belong-to-the-consumer-adapters-live-in-their-own-targets), [R4](../rules.md#r4-one-composition-root), [R7](../rules.md#r7-errors-are-typed-per-context-and-translated-at-the-boundary), [R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary), [R11](../rules.md#r11-platform-code-lives-only-in-adapters), [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema), [R13](../rules.md#r13-localisation-happens-at-the-edges), [R17](../rules.md#r17-dependencies-come-in-through-the-initialiser), [R18](../rules.md#r18-pure-targets-stay-portable-to-android), [R19](../rules.md#r19-long-work-never-runs-on-the-main-actor)

## Context

- **The trade CVs ship inside the app.** Version 1.2 brings the whole CVs of 20 trades in 7 markets, filled from the coach's answers ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md), amendment of 2026-11-29). #866 (its pull request #867 is in review) adds where they live: `TradeCVsBundled` reads one form per trade and market from the app's bundle, with no network; `approved.json` beside the forms lists each form the owner approved, with its SHA-256, the day of the yes and where it was given; a test fails on a form that is not on the list or has another hash, and another on a form whose questions have no words in one of the app's languages (the token-key check).
- **A correction waits for a release.** A wrong line in a trade's CV, or a new trade, reaches people only with the next app version and its review. The owner decided on 2026-12-20 (#868, in 1.2) that the app takes the approved trade CVs from the project's site, so that they change without an app release.
- **ADR 0036 planned this and left it for later.** It wanted the packs as "signed static files that the app syncs in the background" (#230), and its amendment of 2026-11-19 shipped the first whole CVs inside the app, with the sync still to come. Nothing of it is built: the new app makes no network request of its own today. The notes for App Review say so ("The app makes no network requests of its own"), the privacy policy at `https://prestocv.app/privacy.html` says "PrestoCV makes no network connections", and the App Privacy answer is "Data Not Collected" ([store listing](../../release/store-listing.md)). The policy also promises: "If a future version of the app ever sends data anywhere, it will ask for your consent first."
- **The words of every question are in the app.** A form holds bare tokens: its slots, flags, roles and employer types. The coach turns each into catalog keys (`coach.flag.<token>` and the others) and only the views turn a key into text ([R13](../rules.md#r13-localisation-happens-at-the-edges), the coach analysis of #718). `TokenKinds` in `TradeCoach` holds the metadata in code of the flags and slots; a token without it is not asked (`Script.unasked`). The roles and the employer types have catalog keys and no metadata, so only the token-key check of the bundled forms knows whether their words exist.
- **The sizes.** The pilot's forms are 32 to 46 KB of JSON each, 3.4 to 4.4 KB with gzip (measured on 2026-12-20). 140 forms make about 6 MB, about 0.6 MB compressed.
- **The site.** `prestocv.app` is served by GitHub Pages from the public repository of the site, with HTTPS enforced; Cloudflare is its registrar and DNS, with the records not proxied. `.app` is on the HSTS preload list, so every page of it is HTTPS. GitHub Pages is free, with a site of at most 1 GB and a soft limit of 100 GB of traffic a month, and its responses are cached for 10 minutes. GitHub keeps the IP addresses of the visitors of a Pages site in its logs, under its own privacy statement; a site's owner gets no access log.
- **Signatures and hashes on each platform.** CryptoKit has Ed25519 (`Curve25519.Signing`) and SHA-256 on iOS and macOS, and nothing on Linux. Foundation has neither on Linux: that is why the SHA-256 of the bundled forms is a test helper, copied three times. swift-crypto, Apple's own package under Apache-2.0, gives the same API on Linux (its `Crypto` library, 5.4.0 on 2026-12-17), and on Apple platforms defers to CryptoKit; [ADR 0002](0002-cvpdfexporter-standalone-and-portable.md) already names it for hashing. The only outside package the repository depends on today is swift-syntax, for the tools.
- **The owner's constraints (2026-12-20, decided):**
  - only forms the owner approved are published, and never automatically;
  - the signing key is a secret that the owner creates and keeps;
  - the question words stay in the app's catalog: a form that needs a token the installed app has no words for is not used by that app version;
  - the app downloads whole markets, never one trade, and sends nothing about the person;
  - the bundled forms stay the baseline, for the first launch and with no connection;
  - PrestoCV is a side project that must cover its costs: free hosting first ([vision](../../product/vision.md), principle 7);
  - the app and its tools are written in Swift.

## Decision

### 1. Where the files are served

- **Static files on the project's own domain, fetched with a plain HTTPS GET.** The base is `https://prestocv.app/trade-cvs/v1/`, with two kinds of path:
  - `manifest.json`: the signed manifest of every market (section 2);
  - `forms/<market>/<trade>/<sha256>.json`: one approved form, named by the SHA-256 of its bytes.
- **The files are the same for everyone.** No query string, no cookie, no header that tells one device from another (section 9). A file named by its hash never changes, so a refresh that meets a newer manifest in the middle of a publish fails cleanly and keeps what it had.
- **Today the host is GitHub Pages,** from a folder `trade-cvs/` of the site's repository. The app knows only the domain. Moving to another static host, or to the planned Swift server (#132) serving the same paths, is a change of DNS or of the site, never of the app. Any server of the project that serves these paths keeps no per-request record of an IP address (section 9).
- **`v1` is the format of the manifest.** A change that an older app could not read publishes `v2/` beside `v1/`, and `v1/` stays published for the app versions that read only it. Within `v1` the reading is strict (section 3), so a new field of the manifest is a new format, never a silent addition.

### 2. The manifest and its signature

- **One manifest for every market,** in a signed envelope:

  ```json
  {
    "payload": "{\"format\":1,\"sequence\":12, … }",
    "signatures": [{ "key": "<key id>", "signature": "<base64 of 64 bytes>" }]
  }
  ```

  The payload is the manifest's own JSON, carried as a string. The app checks the signature over its exact bytes before it reads it, so no canonical form of JSON is needed, and only the small envelope is read before the check: the manifest's parser never reads unsigned text. As a string, the payload still compresses on the wire.
- **The signed bytes** are the fixed text `PrestoCV trade CVs v1`, a line feed, then the payload's UTF-8 bytes, so a signature made with the key for anything else never passes here.
- **The payload:**

  ```json
  {
    "format": 1,
    "sequence": 12,
    "source": "<the PrestoCV commit the approved list was read from>",
    "forms": [{
      "market": "it-IT", "trade": "cook", "schema": 2, "revision": 3,
      "sha256": "<64 lowercase hex>", "bytes": 32423,
      "vocabulary": { "slots": ["employer", "name", "years"], "flags": ["haccp"], "roles": ["…"], "employers": ["…"] }
    }],
    "withdrawn": [{ "market": "it-IT", "trade": "…", "revision": 2 }]
  }
  ```

  - `sequence` grows by one at each publish; `source` names the commit of the approved list (section 8).
  - Each form entry gives its market and trade, the form's schema version, its **revision** (a number that grows each time the owner approves a change of that trade's form in that market), its SHA-256 and size, and its vocabulary: every token of each kind the form declares.
  - A trade may have one entry per schema, so that app versions that read an older schema keep a form while one is published (section 8).
  - `withdrawn` hides a trade (section 4).
- **The signature is Ed25519.** CryptoKit verifies it in the app with no new dependency, and swift-crypto makes it in the tool on Linux and on a Mac with the same API (section 8). Its keys are 32 bytes, its signatures 64, and its verification has no parameter to get wrong.
- **Size limits,** constants of `TradeCVsUpdates` that a test pins: the manifest file at most 1 MiB; at most 2,000 forms and 2,000 withdrawals; at most 4 signatures; at most 256 tokens per form; a form at most 256 KiB, and exactly the `bytes` of its entry; one refresh downloads at most 16 MiB, and the stored set holds at most 32 MiB. The fetcher counts the bytes as they arrive, after the transfer's own decompression, and cancels at the limit and one byte, so a large or inflating answer is never read whole. Today's set would take about 35 KB of manifest (about 250 bytes an entry, an estimate that the first publish measures) and 6 MB of forms.

### 3. How the app trusts a manifest

- **The public keys are in the app,** as an ordered list of key ids and their 32 bytes, constants that the composition root hands to the adapter ([R4](../rules.md#r4-one-composition-root), [R17](../rules.md#r17-dependencies-come-in-through-the-initialiser)). They are not secrets. The first release that downloads carries two keys: the one the owner signs with, and a standby key, made at the same time and kept apart, for the day the first is lost or leaked.
- **The checks, in this order** ([R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary)): the file within its limit; the envelope read strictly (unknown keys refused; each key id `[a-z0-9-]{1,32}`; each signature 64 bytes of base64); at least one signature that verifies with a key of the app's list; then the payload, read strictly: `format` is 1, `sequence` a whole number from 1 to 2⁵³−1, each trade id `[a-z0-9-]{1,64}`, each hash 64 lowercase hexadecimal characters, each size from 1 to the form limit, no market, trade and schema twice. An entry of a market or a schema that this app version does not know is skipped, not refused: that is how older versions live with newer content.
- **No going back.** The app stores the highest sequence it accepted and the newest key, in the list's order, that signed a manifest it accepted.
  - A manifest signed only by keys older than that newest key is refused: once the owner signs with the standby key, a leaked older key signs nothing the app takes.
  - A manifest that carries a signature of a newer key than the stored one is accepted whatever its sequence, which starts again from it: a leaked key that published a huge sequence cannot block the owner's next manifest.
  - Otherwise a lower sequence is refused as a downgrade or an old manifest replayed, and an equal sequence must have the same payload byte for byte, or it is refused.
- **Rotation.** Keys do not expire, so there is no scheduled rotation. When a key is lost or may have leaked, the owner signs with the standby key, and the next app release carries the standby key and a new standby. During a planned change of key, a manifest carries both signatures, so app versions that know only the old key keep updating. An app version that knows no key still in use keeps its last set: approved content that no longer changes.
- **What a leaked key can still do.** It signs for the app versions that have not yet accepted a manifest signed by the next key, and only if it also reaches them through `prestocv.app`'s HTTPS. Whatever it signs still passes every check of a form below, so the coach asks only questions the app has words for, and every line of the CV it fills is a proposal that the person confirms ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md)).
- **No expiry date.** An app that cannot get a newer manifest keeps using what it has, which is approved content; an expiry would only add a way to fail.

### 4. Which form an app version uses

- **This app version can use an entry** when it reads its form's schema (`TradeCV.decoded(from:)` today reads schema 2) and knows every token of its vocabulary.
- **A token is known when the app's own list has it.** `TokenKinds` already lists the flags and slots the app asks, with their kinds; it gains the roles and employer types the app has words for, so the whole vocabulary is a closed list in code, checked without the catalog. The token-key check of #866 then covers every token of that list, not only those of the bundled forms: a token on the list has its keys in every app language, so a known token is always worded.
- **A token keeps its meaning forever.** A new meaning, or a slot answered another way, is a new token. So an older app that knows a token reads it as the publisher meant it, and no app version needs a table of the versions each form requires.
- **A form needing a token the app does not know is not used by that app version.** It keeps the bundled form of that trade, or the trade is not listed. The newer app version that knows the token uses it.
- **For each market and trade the app takes the usable form with the highest revision**, among the bundled one (its revision is in `approved.json`, section 8) and the entries of the accepted manifest. A replayed old manifest therefore never puts an older form in place of a newer bundled one. A bundled form and an entry with the same revision and different hashes cannot both be approved; if it happens, the bundle wins and the refresh's outcome names the trade.
- **A form whose hash equals the bundled one is not downloaded:** the bundle's bytes serve it.
- **A withdrawal hides a trade** whose best form has a revision no higher than the withdrawal's, the bundled form included. A newer approved form of the trade, bundled or published, is not hidden by it. A trade the manifest simply does not list stays as the bundle has it: only an explicit withdrawal hides one.
- **The coach does not know where a form came from.** It reads the forms of a market through its own port (#718); the composition root implements that port with the merged set of `TradeCVsUpdates` (section 10).

### 5. Refresh

- **No request before the coach is used.** The first start of the coach on a device starts the first refresh; a person who never opens the coach makes no request at all.
- **Then about once a day:**
  - on iOS, a background app refresh task (`BGAppRefreshTask`), asked for 24 hours after the last check and asked again after each run; the system decides when it runs, and it never runs when the person turned Background App Refresh off;
  - at each start of the coach, when the last successful check is older than 24 hours and no attempt was made in the last hour; the coach never waits for it, and uses the set it has at once;
  - on macOS, only at the coach's start, as above.
- **Every market, whole.** A refresh takes the manifest and every usable form it does not hold yet, of every market, never chosen by the person's trade or market (section 9).
- **Low Data Mode is respected.** Every request refuses constrained networks (`allowsConstrainedNetworkAccess = false`): with Low Data Mode on, nothing is downloaded, the refresh ends as `constrained`, and the next window tries again. Cellular networks are allowed: a check is about 10 KB on the wire, and a publish that changes every form about 0.6 MB.
- **Bounded in time.** Each request times out after 15 seconds and the whole refresh after 25, within the half-minute a background task gets; the task's expiration cancels it. A refresh is long work, off the main actor ([R19](../rules.md#r19-long-work-never-runs-on-the-main-actor)); one runs at a time, and a second start joins the one running.
- **Atomic switch.** The new forms are written first, each named by its hash; then the state that names the accepted manifest is replaced in one atomic rename; then the forms no longer named are removed. An app stopped at any point keeps either the old set or the new one, whole.
- **Every form is checked before the switch:** its size, its SHA-256, a strict reading by `TradeCV.decoded(from:)`, its trade and market equal to its entry's, its vocabulary equal to the entry's, and every token known (section 4). One failure fails the whole refresh: a form signed and still wrong is a fault of the publish or an attack, and a partial switch would mix two publishes.
- **On any failure, what the app had stays.** No connection, a constrained network, an HTTP error, a redirect (refused), a body over its limit, a bad envelope, an unknown or retired key, a bad signature, a downgrade, a wrong hash, a form that does not read, the store failing, or a cancellation: the previous accepted set, or the bundle when there is none, stays as it was. Nothing is retried within the same run. Each outcome is a typed code ([R7](../rules.md#r7-errors-are-typed-per-context-and-translated-at-the-boundary)), and a `CancellationError` passes through unchanged.
- **The set in use changes only between coach sessions.** The list of trades reads the set each time it is shown, and a session in progress keeps the form it holds. The person sees no notice of a refresh.

### 6. Where the downloaded set is stored

- **In its own folder,** `TradeCVs/` under the app's Application Support, outside the CVs, their quarantine and the support record; the composition root makes its path. It holds `forms/<sha256>.json` and one state file: the accepted envelope, as received, the highest sequence, the newest key, and the times of the last check and of the last success. The times are the app's own, from the injected clock, so the store reads no file dates (a reason the privacy manifest would have to declare).
- **A versioned format, read strictly** ([R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema)): the state has a `schemaVersion`, and the envelope in it is verified again at each launch. A downloaded form's hash is checked each time it is read; a form that fails falls back to the bundle and is fetched again at the next refresh. A state that cannot be read is a typed error, logged; the bundle serves, and the next refresh replaces the state. Nothing here is the person's, so nothing is quarantined.
- **Protection and backup.** On iOS the files are protected until the first unlock (`completeUntilFirstUserAuthentication`), so that a background refresh can write while the phone is locked; they hold only public files. The folder is excluded from backup: it can always be downloaded again.
- **Erase everything removes the folder too,** as [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema) asks of each new kind of stored data. The app is back to its bundle, and the coach's next start downloads again. Without the stored sequence, an old manifest could be replayed after an erase; the revisions of the bundle (section 4) still keep every trade at least as new as the bundle.

### 7. A CV the person already made never changes

- **A refresh touches only its folder.** It has no port to the CVs.
- **A CV keeps the text it got.** The coach fills the CV once, and the CV keeps each line's text with its line id and source as plain strings ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md); the coach analysis of #718). Nothing in a saved CV is looked up in a form again. Only a new coach session, which the person starts, reads the current form.
- **A session left unfinished resumes with the current form of its trade.** The answers are kept by question, and a token means the same in every revision, so a kept answer still means what the person said. A question the new form no longer asks is dropped at the end, as the session already drops an answer that left its path; a new question is asked. A trade withdrawn meanwhile finishes like a trade with no CV: the answers as given and the template's summary ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md), amendment of 2026-11-29).

### 8. Publishing

- **The approved list is the only source.** `approved.json` on `main`, beside the bundled forms, records every approval (#866). It gains each form's revision, which the approval of a changed form raises. The bundle of a release is the approved set at that release's commit; the manifest is built from the approved set at the commit it names in `source`. So the bundle and the site never disagree about what was approved, only about when, and the revision rule (section 4) makes the newer one win in the app.
- **A publish is a step the owner runs, after the yes.** The yes is the merged pull request that adds the form and its entry to the approved list. Publishing is a second, separate act: on the owner's machine, `trade-cv publish --site <checkout of the site>` (in `Tools/TradeCVTool`):
  - refuses a working tree that is not clean or a commit that is not on `origin/main`, and names that commit in `source`;
  - checks what the build checks: every form on the approved list with its hash, every entry with its form, the strict reading, the token-key check against `main`'s catalog and `TokenKinds`, and the trade CV check (`faults(of:norms:)`) against the market's norm lists, where an error refuses;
  - reads and verifies the manifest the site serves now, and refuses a changed form whose revision is not higher than the published one, and a published trade missing from the approved list unless the owner names it with `--withdraw <market>/<trade>`;
  - carries the entries of an older schema from the published manifest, unchanged, until the owner drops them;
  - shows what changes (forms added, changed and withdrawn), asks the owner for the private key, signs, and writes the forms and the new manifest into the site's checkout, removing the form files that neither the new nor the previous manifest names.

  `--check` does all of it except asking for the key and signing, so a reviewer, a script or a pull request can run it. `trade-cv verify https://prestocv.app/trade-cvs/v1/` reads the live files with the same rules as the app; the owner runs it after the site's push.
- **Nothing can publish without the owner.** The private key is never in a file of a checkout, an environment variable, an argument, a CI secret or a scheduled job: the tool reads it from the terminal, without echo, and keeps it only in memory. Where the owner keeps it is open question 2. `trade-cv keygen` makes a key pair in the owner's terminal: it prints the private key once, for the owner to store, and the key id and public key for the app's code, and writes no file.
- **The tool uses swift-crypto.** `Tools/TradeCVTool` gains its first outside package, swift-crypto (`Crypto`), pinned in its `Package.resolved`, to sign with Ed25519 and to hash on Linux, where the owner's machine runs it, and on a Mac. Why a dependency: Foundation offers neither on Linux, a signature is no place for hand-written cryptography, and swift-crypto is Apple's own package with CryptoKit's API, so the tool and the app share one format, and a fixture signed by the tool is verified by the app's CryptoKit adapter in its tests. The app gains no dependency.
- **The manifest's model is shared.** The tool encodes the manifest with the types of `TradeCVsUpdates` that the app decodes, so the two cannot drift apart. The approved list's reader moves from the tests of `TradeCVsBundled` into that target, so the tool and the build read it the same way.

### 9. Privacy

- **What the app sends:** HTTPS GETs of the paths of section 1, the same for every device. There is no query, no cookie, no account and no identifier, and the system keeps no cache of the answers. The adapter sets the headers it sends: a fixed `User-Agent`, `PrestoCV`, with no version, and no language of the device. A refresh never depends on the person: not on their trade, their answers or the markets they used.
- **What the host can see:** the IP address, the time and the paths, which are the same for everyone. GitHub, the host today, may keep IP addresses in its logs under its own privacy statement; the project receives no access log and keeps none. A server of the project that serves these paths later keeps no per-request record of an IP address beyond answering it, only counts (#132).
- **What the app records:** the outcome of each refresh, as codes through the log ([ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md)), and so in the support record ([ADR 0043](0043-keep-a-bounded-record-of-the-log-for-support.md)): no URL and no address.
- **The texts to recheck with the owner before 1.2 is submitted** (open question 1):
  - the privacy policy: "What the app sends" says that the app makes no network connections;
  - the notes for App Review: "Network and data" says that the app makes no network requests of its own;
  - the App Privacy answers, "Data Not Collected": the app sends nothing about the person, and the project can access nothing a request carries;
  - the privacy manifest: no tracking domain, no collected data type, and no new reason of a required-reason API (the store reads no file dates and uses no `UserDefaults`);
  - the listing's privacy paragraph, "PrestoCV never sends your CVs anywhere on its own", stays true.

### 10. Targets and edges

- **The ports.** `TradeCVsUpdates` declares what it needs ([R3](../rules.md#r3-ports-belong-to-the-consumer-adapters-live-in-their-own-targets)): a fetch of a path within a byte limit; the check of a signature and the SHA-256 of some bytes; the store of the downloaded set; the baseline (the bundled forms and their approved entries); and a clock. Each is `Sendable` and `async` where it touches the network or the disk, and lets a `CancellationError` through.
- **The network adapter lives in `TradeCVsUpdatesNetwork`,** Apple-only, because of CryptoKit and of the constrained-network flags of `URLSession`. It holds the fetcher, with its configuration (ephemeral; no cookies, no cache, no credentials; constrained networks refused; redirects refused; the timeouts and the byte limits above), and the CryptoKit check of signatures and hashes. The base URL and the keys come from the composition root.
- **The store lives in `TradeCVsUpdatesFiles`,** which builds and runs its tests on Linux; the file protection and the backup exclusion are under platform conditions there, as [R11](../rules.md#r11-platform-code-lives-only-in-adapters) allows in an adapter.
- **`TradeCVsBundled` implements the baseline port** beside its own `BundledTradeForms`.
- **The app.** The composition root builds the refresh and the merged set and gives the coach's port its implementation; it alone makes the fetcher and the store (R4; the checker's `infrastructureConstruction` lists their types). `PrestoCVWorkflowPorts` gains `TradeFormsRefreshing`, which the coach's view model calls at the coach's start and which logs and never throws. On iOS, `App/` runs the background task with SwiftUI's `backgroundTask(.appRefresh(_:))`, and `Platform/` asks for the next one through `BGTaskScheduler`; the target's `Info.plist` declares the task's identifier (`BGTaskSchedulerPermittedIdentifiers`) and the `fetch` background mode.
- **The rows `modules.md` will need,** in the pull requests that build them, not in this one:

  | Target | Change | Layer | Platforms | May import |
  |---|---|---|---|---|
  | `TradeCVsUpdates` | new, package `TradeCVs` | domain and application: the manifest and its envelope, the trust rule, the choice of forms, the refresh, the merged set | iOS, macOS, Linux ✓, Android ✓ | `TradeCVs`, `TradeCoach`, Foundation |
  | `TradeCVsUpdatesFiles` | new, package `TradeCVs` | outbound adapter: the downloaded set on disk | iOS, macOS, Linux ✓ | `TradeCVsUpdates`, Foundation, Synchronization |
  | `TradeCVsUpdatesNetwork` | new, package `TradeCVs` | outbound adapter: the HTTPS fetch, the signature and the hash | iOS, macOS | `TradeCVsUpdates`, Foundation, CryptoKit, Synchronization |
  | `TradeCVsBundled` | adds an edge | outbound adapter | unchanged | adds `TradeCVsUpdates` |
  | `PrestoCVWorkflowPorts` | adds a port | app ports | unchanged | unchanged |
  | `PrestoCVComposition` | adds edges | composition root | unchanged | adds `TradeCVsUpdates`, `TradeCVsUpdatesFiles`, `TradeCVsUpdatesNetwork`, `TradeCVsBundled` |
  | `Platform/` | adds a framework | the app's platform shims | unchanged | adds BackgroundTasks |
  | `TradeCVPublishing` | new, `Tools/TradeCVTool` | tool library: the manifest built and checked from the approved list, through ports | tool | Foundation, `TradeCVs`, `TradeCoach`, `TradeCVsUpdates` |
  | `TradeCVEdge` | adds a package | tool edge: signing, hashing, the key read from the terminal | tool | adds `Crypto` |

  The `TradeCVs` package stays free of other packages of the repository: the refresh returns its outcome, and the app logs it.

### 11. Out of scope

- **The words of the questions online.** They stay in the app's catalog (ADR 0036, R13); a form that needs new words waits for the app version that has them.
- **Anything per person:** a form chosen for the person, a request that depends on their trade, answers, market or language, or anything sent about them.
- **The server itself** (#132). It may serve these paths later, under the rule of section 9.
- **The skill packs of #230,** the open-data copy of the CVs in PrestoCV-data (ADR 0036), the designs and any other content: each can reuse this format with its own decision.
- **A screen about updates,** and a background refresh on macOS.

## Consequences

- **Easier.**
  - A corrected trade CV, or a new trade whose tokens the app knows, reaches people within a day of its publish, with no app release and no review.
  - The bundle still works alone: on the first launch, with no connection, after a failed refresh and after an erase.
  - Moving the files to another host, or to the project's server, needs no app change.
  - The trust lies in the signature, not in the host: a host, a DNS record or a cache that serves something else gets it refused.
- **Harder.**
  - The app makes its first network requests of its own, although the coach itself still works with none: the privacy policy, the notes for App Review and perhaps the App Privacy answers change before 1.2 (open question 1).
  - The owner keeps two private keys safe, with a copy of each away from the machine, and types one at each publish. Losing both means an app release with new keys, and until people update, their apps keep the last set they had.
  - A publish has two steps after the approval: the signed publish and the push of the site. The approved list and the site can be apart in time, never in content.
  - A new token still needs an app release; only forms that reuse known tokens travel online. The token list in code grows by the roles and the employer types.
  - The site serves the form files of two publishes, at most about 12 MB, and its repository's history grows by the changed forms of each publish.
  - The security review covers more paths: `docs/maintainers/security-areas.txt` gains the three new targets, the publishing and signing code of the tool, and this ADR, in the pull requests that add them.
- **Cost ([vision](../../product/vision.md), principle 7).** GitHub Pages is free. A check is about 10 KB on the wire and a publish that changes every form about 0.6 MB per device, both estimates for 140 forms.
  - With no users: nothing.
  - With 1,000 users: about 0.3 GB of checks a month, and 0.6 GB for each full publish.
  - With 100,000 users: about 30 GB of checks a month, and 60 GB for each full publish, near GitHub Pages' soft limit of 100 GB a month. The answer then is a static host that does not bill traffic (Cloudflare Pages or R2), by a DNS change and with no app change.
  - What limits it when the money runs out: nothing; the files are static and the app keeps working on its last set or its bundle if the host goes away.
- **Checks,** in the pull requests that build this:
  - the pure rules, on Linux with test doubles: a manifest over its limit, an unknown key in the envelope or the payload, an unknown key id, a retired key, a bad signature, a downgrade, an equal sequence with another payload, a newer key that resets the sequence, an entry of an unknown market or schema skipped, a form with an unknown token not used and the bundled one kept, a trade listed only by the bundle, the revision rule against the bundle, an equal revision with another hash, a withdrawal and a newer form after it, a form equal to the bundled one not fetched;
  - the refresh: a partial download, a wrong hash, a form that does not read or is of another trade or market, a form whose vocabulary differs from its entry, the byte limits counted as the bytes arrive, no connection, a constrained network, a redirect, a cancellation at each step, one refresh at a time, the first launch with only the bundle, and no request before the coach is used;
  - the store, on Linux in temporary folders: the atomic switch with a stop before and after the rename, the forms no longer named removed, a stored form whose hash changed, a state that does not read, the erase, the backup exclusion and the protection where they apply;
  - a CV made before a refresh that changes its trade's form stays byte for byte the same, and a session left open resumes with the new form;
  - the network adapter, on the Mac against a server on the machine: the headers it sends (a fixed agent, no language, no cookie), the refusal of a redirect, the limit counted after decompression, and its configuration (constrained networks refused, no cache, no cookies) with the mapping of a constrained failure to its code;
  - the CryptoKit adapter verifies a fixture manifest signed by the tool with a key made for the test, whose private half is not kept (ADR 0041); the tool's tests make their own keys when they run;
  - the token-key check covers every token of `TokenKinds`;
  - the publishing rules of section 8, each on fixtures, and `--check` in the tool's tests.
- **Follow-ups.** [R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary) gains the downloaded manifest and forms as untrusted input, entering through the refresh only; `approved.json` gains the revision; `TokenKinds` gains the roles and employer types; `modules.md`, `rules.json` and the security areas change with the code, in the same pull requests.

## Alternatives considered

- **One manifest per market, and only the markets the person uses.** Smaller downloads, but each request names the person's market, and seven manifests mean seven sequences to keep. One manifest of every market reveals nothing beyond the IP address, and costs about 0.6 MB once, then only what changes (open question 3).
- **The form of the person's trade only.** Refused by the owner: the request would say which trade the person picked.
- **HTTPS alone, with no signature.** Then whoever controls the host, the site's repository, the DNS or a cache controls what the coach proposes. The signature adds a key that only the owner holds.
- **Pinning the site's certificate.** It breaks at each renewal and at each change of host, and the signature already protects the content.
- **A detached signature file.** A second request, and a cache can serve a new manifest with an old signature, which fails until both agree. The envelope is one file.
- **Signing a canonical form of the JSON.** There is no canonical JSON in Foundation, and every encoder would have to agree on it. Signing the payload's bytes needs none.
- **The lowest app version, or a catalog version, per form.** The publishing step would have to know which tokens each released version knows, from that version's code. The app already knows its own tokens, and a token never changes its meaning, so the vocabulary in the entry is enough.
- **An expiry date in the manifest, or the whole of The Update Framework.** An app that cannot refresh keeps approved content anyway, so an expiry adds a failure and no safety; TUF's roles and threshold signatures are more machinery than one owner with two keys needs.
- **ECDSA on P-256.** Also in CryptoKit and swift-crypto, but its signatures need a random number at each signing and come in two encodings; Ed25519 has neither problem.
- **Hand-written Ed25519, or an outside tool (`openssl`, `minisign`, `ssh-keygen`).** Cryptography written for one project is the riskiest code it could hold, and an outside command would leave Swift and add a tool to install on each machine.
- **swift-crypto in the app too.** It would let the verification run in Linux tests, but it adds a package to the app for what CryptoKit already does; the shared fixture covers the agreement of the two.
- **A signing job in CI, or on a schedule.** The key would live in a CI secret, and a publish could happen without the owner, which the owner ruled out. GitHub Actions also stays off for this repository.
- **The private key in a file of the secrets bundle (ADR 0041).** Any process of the owner's account could sign, a scripted one included (open question 2).
- **The planned server now** (#132). It costs money and attention before it is needed; static files do the same job for free, and the server can take the same paths later.
- **Serving from `raw.githubusercontent.com` or from the data repository's own Pages.** Not the project's domain: moving would need an app change. One domain for the site and the files keeps the exit open.
- **Conditional requests with an `ETag`.** A server can use an `ETag` to tell devices apart, so the app sends none; a check costs about 10 KB without it.
- **Silent push notifications to start a refresh.** They need a server and a device token, an identifier for each device.
- **A background `URLSession` download.** Made for large files that outlive the app; these are small, and a refresh within the background task's half-minute is simpler.
- **Keeping the set in `Caches`.** The system may empty it at any time, and the stored sequence with it; Application Support, excluded from backup, keeps both.
- **The full trade CV check on the device.** It needs the norm lists of each market, which the app does not carry; the publish runs it, and the device checks what can change between the publish and the phone.
- **Asking the person before the first download.** It sends nothing about them; the trade-off is open question 1.

## Open questions for the owner

Each with the recommended option first.

1. **Does a download of public files need the person's consent?**
   - **(a) No dialog and no switch,** recommended: the request carries nothing about the person, the project can access nothing it carries, and no request happens before the coach is used. The App Privacy answer stays "Data Not Collected"; before 1.2 is submitted, the privacy policy's "What the app sends" and the notes for App Review say that the app downloads the trade CVs from `prestocv.app` and what the host can see. The policy's promise to ask before sending data is read as data about the person; if you read it as any connection, (c) applies, or the promise is reworded first.
   - (b) A switch in Settings, on by default, that stops the downloads.
   - (c) Ask before the first download.
2. **Where do the two private keys live?**
   - **(a) In your password manager,** recommended, each with a copy kept off the computer; you paste the key at each publish, and no file holds it.
   - (b) In files encrypted with a passphrase you type at each publish; this adds swift-crypto's `CryptoExtras` for the passphrase.
   - (c) In files of the secrets bundle outside the repository, readable by your account only (ADR 0041): simpler, but any program you run, an agent included, could sign.
3. **Which markets does an app download?**
   - **(a) Every market,** recommended: the request names no market, for about 0.6 MB once and then only what changes.
   - (b) Only the markets the person used: smaller, but each request names the market.
4. **When does the first request happen?**
   - **(a) At the first start of the coach,** recommended: a person who never uses the coach never reaches the network.
   - (b) At the first launch: corrections arrive before the coach is opened, for everyone.
5. **May a published manifest withdraw a trade?**
   - **(a) Yes, by an explicit withdrawal** that you approve like a form, recommended: a form found wrong after a release disappears within a day.
   - (b) No: only corrections travel online, and a wrong form stays until a corrected one is published or the next release.
6. **Which host?**
   - **(a) GitHub Pages of the site's repository now,** recommended: free, already serving `prestocv.app`, and left by a DNS change if the traffic nears its limit.
   - (b) Cloudflare Pages now: no traffic limit, but one more service to set up and watch.
