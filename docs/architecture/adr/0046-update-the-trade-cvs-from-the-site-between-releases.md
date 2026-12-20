# 0046. Update the trade CVs from the project's site between releases

- **Status:** Proposed
- **Date:** 2026-12-20
- **Related:** issue #868 (this decision, in 1.2), #866 and its pull request #867 (the bundled forms, the approved list and the token-key check, which become the baseline), #230 (the same pattern for the skill packs), #507 (the trade CVs), #718 and #719 (the coach), #132 (the planned server); [ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md) (completed by this one), [ADR 0041](0041-keep-secrets-out-of-the-repository.md), [ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md), [ADR 0043](0043-keep-a-bounded-record-of-the-log-for-support.md), [ADR 0039](0039-keep-long-work-off-the-main-actor.md), [ADR 0026](0026-keep-the-core-portable-to-android.md), [ADR 0002](0002-cvpdfexporter-standalone-and-portable.md); [R3](../rules.md#r3-ports-belong-to-the-consumer-adapters-live-in-their-own-targets), [R4](../rules.md#r4-one-composition-root), [R7](../rules.md#r7-errors-are-typed-per-context-and-translated-at-the-boundary), [R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary), [R11](../rules.md#r11-platform-code-lives-only-in-adapters), [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema), [R13](../rules.md#r13-localisation-happens-at-the-edges), [R17](../rules.md#r17-dependencies-come-in-through-the-initialiser), [R18](../rules.md#r18-pure-targets-stay-portable-to-android), [R19](../rules.md#r19-long-work-never-runs-on-the-main-actor)

## Context

- **The trade CVs ship inside the app.** Version 1.2 brings the whole CVs of 20 trades in 7 markets, filled from the coach's answers ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md), amendment of 2026-11-29). #866 (its pull request #867 is in review) adds where they live: `TradeCVsBundled` reads one form per trade and market from the app's bundle, with no network; `approved.json` beside the forms lists each form the owner approved, with its SHA-256, the day of the yes and where it was given; a test fails on a form that is not on the list or has another hash, and another on a form whose questions have no words in one of the app's languages (the token-key check).
- **A correction waits for a release.** A wrong line in a trade's CV, or a new trade, reaches people only with the next app version and its review. The owner decided on 2026-12-20 (#868, in 1.2) that the app takes the approved trade CVs from the project's site, so that they change without an app release.
- **ADR 0036 planned this and left it for later.** It wanted the packs as "signed static files that the app syncs in the background" (#230), and its amendment of 2026-11-19 shipped the first whole CVs inside the app, with the sync still to come. Nothing of it is built: the new app makes no network request of its own today. The notes for App Review say so ("The app makes no network requests of its own"), the privacy policy at `https://prestocv.app/privacy.html` says "PrestoCV makes no network connections", and the App Privacy answer is "Data Not Collected" ([store listing](../../release/store-listing.md)). The policy also promises: "If a future version of the app ever sends data anywhere, it will ask for your consent first."
- **The words of every question are in the app.** A form holds bare tokens: its slots, flags, roles and employer types. The coach turns each into catalog keys (`coach.flag.<token>` and the others) and only the views turn a key into text ([R13](../rules.md#r13-localisation-happens-at-the-edges), the coach analysis of #718). `TokenKinds` in `TradeCoach` holds the metadata in code of the flags and slots; a token without it is not asked (`Script.unasked`). The roles and the employer types have catalog keys and no metadata, so only the token-key check of the bundled forms knows whether their words exist.
- **The check of a trade's CV is pure.** `faults(of:norms:)` in `TradeCVs` reads a form and the norm lists of its market and returns its faults by kind. Every kind but one reads only the form and the constants of `TradeCVs` (`PrintLimits`, `ShortName.longest`); `normNotOnList` compares each norm the form names with the official list of its market (`NormList`), which the tool reads from a file it is given (`--norms`) and the app does not carry. `onlyGendered` is a warning, which does not stop a form.
- **The sizes.** The pilot's forms are 32 to 46 KB of JSON each, 3.4 to 4.4 KB with gzip (measured on 2026-12-20). 140 forms make about 6 MB, about 0.6 MB compressed.
- **The site.** `prestocv.app` is served by GitHub Pages from the public repository of the site, with HTTPS enforced; Cloudflare is its registrar and DNS, with the records not proxied. `.app` is on the HSTS preload list, so every page of it is HTTPS. GitHub Pages is free, with a site of at most 1 GB and a soft limit of 100 GB of traffic a month, and its responses are cached for 10 minutes. A site's owner gets no access log.
- **What GitHub keeps of a visit** (read on 2026-12-20). The [GitHub Pages documentation](https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages) says that on each visit of a Pages site "the visitor's IP address is logged and stored for security purposes", whether or not the visitor has a GitHub account. GitHub's [general privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement), which does not name Pages, says that GitHub logs the date and time and the pages viewed of visits to its websites; it gives no fixed retention for people without an account (it depends on the purpose and on legal obligations); and it stores and processes data in the United States among other countries, relying on the EU-U.S. Data Privacy Framework and on the European Commission's standard contractual clauses for data from the EU, the UK and Switzerland.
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
- **The files are the same for everyone.** No query string, no cookie, no header that tells one device from another (section 9). A file named by its hash never changes, so a refresh that meets a newer manifest in the middle of a publish misses only the forms not there yet: their trades keep what they had, and the next refresh fetches them (section 5).
- **Every URL is built from validated parts.** The adapter appends to the base, one path component each, the market, the trade and the hash of an entry, after the strict reading of section 3 has matched each against its pattern. No string of the manifest is ever put into a URL as it is, and the store names its files from the validated hash the same way (section 6).
- **Today the host is GitHub Pages,** from a folder `trade-cvs/` of the site's repository: a default the owner may change. The app knows only the domain. Moving to another static host, or to the planned Swift server (#132) serving the same paths, is a change of DNS or of the site, never of the app. Any server of the project that serves these paths keeps no per-request record of an IP address (section 9).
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
    "withdrawn": [{ "market": "it-IT", "trade": "…", "revision": 4 }]
  }
  ```

  - `sequence` grows by one at each publish; `source` names the commit of the approved list (section 8).
  - Each form entry gives its market and trade, the form's schema version, its **revision** (a number that grows each time the owner approves a change of that trade's form in that market), its SHA-256 and size, and its vocabulary: every token of each kind the form declares.
  - A trade may have one entry per schema, so that app versions that read an older schema keep a form while one is published (section 8).
  - `withdrawn` hides a trade, at the revision its approval took (section 4).
  - Nothing in the payload names a key: a manifest cannot change which keys the app trusts (section 3).
- **The signature is Ed25519.** CryptoKit verifies it in the app with no new dependency, and swift-crypto makes it in the tool on Linux and on a Mac with the same API (section 8). Its keys are 32 bytes, its signatures 64, and its verification has no parameter to get wrong.
- **Size limits,** constants of `TradeCVsUpdates` that a test pins: the manifest file at most 1 MiB; at most 2,000 forms and 2,000 withdrawals; at most 4 signatures; at most 256 tokens per form; a form at most 256 KiB, and exactly the `bytes` of its entry; one refresh downloads at most 16 MiB, and the stored set holds at most 32 MiB. The fetcher counts the bytes as they arrive, after the transfer's own decompression, and cancels at the limit and one byte, so a large or inflating answer is never read whole. Today's set would take about 35 KB of manifest (about 250 bytes an entry, an estimate that the first publish measures) and 6 MB of forms.

### 3. How the app trusts a manifest

- **The public keys are in the app,** as a list of key ids and their 32 bytes, constants that the composition root hands to the adapter ([R4](../rules.md#r4-one-composition-root), [R17](../rules.md#r17-dependencies-come-in-through-the-initialiser)). They are not secrets. Each release that downloads carries two: the **active key**, which the owner signs with, and the **next key**, made at the same time and kept apart, ready for a planned rotation or for the day the active key is lost or leaked.
- **The keys the app trusts change only with an app release.** No manifest can add, promote or retire a key: the envelope carries signatures and nothing else, the payload names no key, and every key of the app's list counts the same. An earlier draft let a manifest signed by a newer key retire the older ones and start the sequence again; it is removed. With it, a leaked next key would let a thief retire the owner's active key on every device that took the thief's manifest, and lock the owner's key out there for good. With the keys fixed by the release, what a leaked key can do ends with the release that drops it.
- **The checks, in this order** ([R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary)):
  - the file within its limit;
  - the envelope read strictly: unknown keys refused, each key id matching `^[a-z0-9-]{1,32}$`, each signature 64 bytes of base64;
  - at least one signature that verifies with a key of the app's list; a signature by a key the list does not have is ignored;
  - then the payload, read strictly: `format` is 1; `sequence`, each `schema` and each `revision` are whole numbers from 1 to 2⁵³−1; in the form entries and the withdrawals alike, each `market` matches `^[a-z]{2}-[A-Z]{2}$`, each `trade` `^[a-z0-9-]{1,64}$` and each `sha256` `^[0-9a-f]{64}$`; each size is from 1 to the form limit; no market, trade and schema twice, and no market and trade withdrawn twice.

  A payload that breaks one of these is refused whole. An entry of a market or a schema that this app version does not know, but that matches the patterns, is skipped, not refused: that is how older versions live with newer content.
- **No going back.** The app stores the highest sequence it accepted. A lower sequence is refused as a downgrade or an old manifest replayed, and an equal sequence must have the same payload byte for byte, or it is refused. The rule is the same whichever key of the list signed. At each launch the stored envelope is verified again with the app's list (section 6): when a release has dropped its key, the stored state is discarded with its sequence, so a huge sequence signed with a dropped key does not outlive the update that drops it.
- **Rotation.** Keys do not expire, so there is no scheduled rotation.
  - **Planned:** once the release that carries the next key is in use, the owner signs with it; a later release drops the old key and carries a new next key. A manifest signed only by the new key stops updates on every release that lists only the old key, because none of its signatures is one that release knows. So manifests carry both signatures until every release that lists only the old key has passed its download date above; only then does the owner sign with the new key alone.
  - **Active key lost:** the owner signs with the next key at once, every app version that lists it keeps updating, and the next release carries a new next key.
  - **Active key leaked:** the owner signs with the next key, and the next app release drops the leaked one. Until people update, their app versions still take what the leaked key signs; the checks the device runs on each form (section 5) limit what it can do.
  - **Both keys lost or leaked:** a release with two new keys. Until people update, their apps keep the last set they accepted.
- **Downloads end after a set time, fixed in the release.** A phone that never updates would trust a leaked key for ever, because the list of keys changes only with an app release. So each release that downloads carries a date, fixed at its build, 12 months after its release, a default the owner may change; after it the app makes no request and uses its bundle alone. This is the simplest answer that no manifest can change: a per-form minimum version in the manifest would be a value signed by the very key that may have leaked, so a thief could lower it, and a count of releases would need the app to learn of newer releases from outside. The date is a constant of the release, read against the clock of the device, and is no part of the trust in a manifest. The cost: a person who does not update for a year gets no corrections online, only those of the bundle, and the coach still works.
- **What a leaked key can still do,** on the app versions that list it, until they update or their download date of this section passes, and only if what it signs reaches them through `prestocv.app`'s HTTPS: publish forms that pass every check of the device (section 5), so that the coach asks only questions the app has words for and the CV states no fact outside the person's answers; name in a form a norm that is not on its market's list, the one check the device cannot run; withdraw a trade, within the bound of section 4; give a form a high revision; and publish a huge sequence that keeps the owner's next manifests out until the release that drops the key. Every line of the CV it fills is still a proposal that the person confirms ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md)).
- **No expiry date, and a frozen host is accepted.** Whoever controls the host, the site's repository, or the DNS together with a certificate for the domain can freeze updates: serve the last manifest for ever, or nothing (an older one is refused). With no expiry the app cannot tell a freeze from a quiet month. This is accepted: the app keeps what it has, which is approved content, the bundled forms stay, and each release's bundle brings its own newer revisions (section 4). An expiry would only add a way to fail.

### 4. Which form an app version uses

- **This app version can use an entry** when it reads its form's schema (`TradeCV.decoded(from:)` today reads schema 2) and knows every token of its vocabulary.
- **A token is known when the app's own list has it.** `TokenKinds` already lists the flags and slots the app asks, with their kinds; it gains the roles and employer types the app has words for, so the whole vocabulary is a closed list in code, checked without the catalog. The token-key check of #866 then covers every token of that list, not only those of the bundled forms: a token on the list has its keys in every app language, so a known token is always worded.
- **A token keeps its meaning forever.** A new meaning, or a slot answered another way, is a new token. So an older app that knows a token reads it as the publisher meant it, and no app version needs a table of the versions each form requires.
- **A form needing a token the app does not know is not used by that app version,** nor downloaded by it. It keeps the bundled form of that trade, or the trade is not listed. The newer app version that knows the token uses it.
- **For each market and trade the app takes the usable form with the highest revision**, among the bundled one (its revision is in `approved.json`, section 8), the entries of the accepted manifest whose forms passed the checks of section 5, and the form the trade had before when its new one failed them. A replayed old manifest therefore never puts an older form in place of a newer bundled one. A bundled form and an entry with the same revision and different hashes cannot both be approved; if it happens, the bundle wins and the refresh's outcome names the trade.
- **A form whose hash equals the bundled one is not downloaded:** the bundle's bytes serve it.
- **A withdrawal hides a trade** whose best form has a revision no higher than the withdrawal's, the bundled form included. The approval of a withdrawal raises the trade's revision like the approval of a changed form, so a withdrawal's revision is one more than the trade's highest, and a form approved after it has a higher one and is not hidden. A trade the manifest simply does not list stays as the bundle has it: only an explicit withdrawal hides one. Withdrawals are allowed, each approved by the owner like a form: a default the owner may change (without them, a wrong form stays until a corrected one is published or the next release).
- **A withdrawal is bounded.** It is valid only up to one more than the highest revision the app knows for that market and trade: of its bundled form, of the form it holds from an earlier manifest, and of the trade's entries in the same manifest. A withdrawal beyond that is skipped and logged with a typed outcome, and the trade stays as it is. This guards against the owner's error, a revision typed wrong, and against a withdrawal signed with a leaked key at a huge revision: either would otherwise hide the trade until a form of a higher revision existed, past the bundled forms of every later release. A leaked key can still raise a trade's revision with a form entry; that, like the rest of what it signed, ends with the release that drops it (section 3). The cost: an app version that never knew the trade's newest revision (an older bundle, and the newer form never downloaded) ignores the withdrawal and keeps the bundled form approved for its own release.
- **The coach does not know where a form came from.** It reads the forms of a market through its own port (#718); the composition root implements that port with the merged set of `TradeCVsUpdates` (section 10).
- **A downloaded form that fails at run time falls back.** If the coach or the filler still fails on a downloaded form, a fault the checks of section 5 did not foresee, the coach reports it through that port, the failure is logged with a typed code, and the merged set sets the form's hash aside in its state. The app falls back to the form the trade had before, an earlier good download if there is one, then the bundled form, and hides the trade only if there is neither. A session in progress goes on as section 7 says of a resumed one: with the form it falls back to and the answers kept by token, or, with none, like a trade withdrawn meanwhile. A later form with another hash is tried as usual.

### 5. Refresh

- **No request before the coach is used.** The first start of the coach on a device starts the first refresh, a default the owner may change; a person who never opens the coach makes no request at all.
- **Then about once a day:**
  - on iOS, a background app refresh task (`BGAppRefreshTask`), asked for 24 hours after the last check and asked again after each run; the system decides when it runs, and it never runs when the person turned Background App Refresh off;
  - at each start of the coach, when the last successful check is older than 24 hours and no attempt was made in the last hour; the coach never waits for it, and uses the set it has at once;
  - on macOS, only at the coach's start, as above.
- **Every market, whole,** a default the owner may change. A refresh takes the manifest and every usable form it does not hold yet, of every market, never chosen by the person's trade or market (section 9).
- **Low Data Mode is respected.** Every request refuses constrained networks (`allowsConstrainedNetworkAccess = false`): with Low Data Mode on, nothing is downloaded, the refresh ends as `constrained`, and the next window tries again. Cellular networks are allowed: a check is about 10 KB on the wire, and a publish that changes every form about 0.6 MB.
- **Bounded in time.** Each request times out after 15 seconds and the whole refresh after 25, within the half-minute a background task gets; the task's expiration cancels it. A refresh, the checks of its forms included, is long work, off the main actor ([R19](../rules.md#r19-long-work-never-runs-on-the-main-actor)); one runs at a time, and a second start joins the one running.
- **Every downloaded form is checked on the device before use:**
  - its size, equal to its entry's `bytes`, and its SHA-256, equal to its entry's;
  - a strict reading by `TradeCV.decoded(from:)`, its trade and market equal to its entry's, and its vocabulary equal to the entry's;
  - the token check: every token of it known to this app version (section 4);
  - the pure check of `TradeCVs`, `faults(of:norms:)`, called with no norm lists. Every fault it finds refuses the form, except two kinds: `onlyGendered`, a warning that the publish lets through too, and `normNotOnList`. So the device runs `statesAFact`, `repeatsALine`, `undeclaredToken`, `tooFewWordings`, `tooManyWordings`, `notAShortName`, `tooManyCoreLines`, `levelDutyDoesNotFit` and `notOneSentence`: each reads only the form and the constants of `TradeCVs`, which the app already links. `normNotOnList` cannot run there: it compares each norm the form names, by id, title and short name, with the official list of its market, which the publish reads from its source and the app does not carry; with no list it would name every norm. The publish runs it (section 8).
- **The outcome is per form.** A form that fails any check is skipped and logged with a typed outcome that names its market, its trade and the check; its trade keeps the form it had, an earlier good download first, then the bundled form, and is hidden only if there is neither; the rest of the refresh goes on and switches.
  - A form that could not be downloaded, or whose bytes do not match its hash, is fetched again at the next refresh: the host or the transfer failed, not the form.
  - A form whose bytes match its hash and fail a later check is set aside by its hash in the state and not fetched again: the signed form itself is wrong.

  Why per form: each form is approved and signed on its own, and the revision rule already orders forms of different origins, the bundle beside the site, so a set that keeps one trade's earlier form is consistent. Failing the whole refresh would let one wrong form, published by mistake or with a leaked key, stop every correction of every market.
- **Atomic switch.** The new forms are written first, each named by its hash; then the state that names the accepted manifest and the forms in use is replaced in one atomic rename; then the forms no longer named are removed. An app stopped at any point keeps either the old set or the new one, whole.
- **When the whole refresh fails, what the app had stays.** No connection, a constrained network, an HTTP error or a redirect (refused) on the manifest, a manifest over its limit, a bad envelope, no signature by a key of the app's list, a bad signature, a payload that does not read, a downgrade, the store failing, the time limit, or a cancellation: the previous accepted set, or the bundle when there is none, stays as it was. Nothing is retried within the same run. Each outcome, of the refresh and of each form, is a typed code ([R7](../rules.md#r7-errors-are-typed-per-context-and-translated-at-the-boundary)), and a `CancellationError` passes through unchanged.
- **The set in use changes only between coach sessions.** The list of trades reads the set each time it is shown, and a session in progress keeps the form it holds, unless that form fails at run time (section 4). The person sees no notice of a refresh.

### 6. Where the downloaded set is stored

- **In its own folder,** `TradeCVs/` under the app's Application Support, outside the CVs, their quarantine and the support record; the composition root makes its path. It holds `forms/<sha256>.json`, named from the validated hash, and one state file:
  - the accepted envelope, as received, and the highest sequence;
  - for each market and trade whose form came from a manifest, that form's entry and the id of the key that signed its manifest, so that a trade whose new form failed keeps its earlier one;
  - the hashes set aside (sections 4 and 5);
  - the times of the last check and of the last success. The times are the app's own, from the injected clock, so the store reads no file dates (a reason the privacy manifest would have to declare).
- **A versioned format, read strictly** ([R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema)): the state has a `schemaVersion`. At each launch the envelope in it is verified again with the app's list of keys: one that no longer verifies, because a release dropped its key, discards the state, its sequence and its forms, and the bundle serves until the next refresh; a kept form whose key the list no longer has is dropped the same way. A downloaded form's hash is checked each time it is read; a form that fails falls back to the bundle and is fetched again at the next refresh. A state that cannot be read is a typed error, logged; the bundle serves, and the next refresh replaces the state. Nothing here is the person's, so nothing is quarantined.
- **Protection and backup.** On iOS the files are protected until the first unlock (`completeUntilFirstUserAuthentication`), so that a background refresh can write while the phone is locked; they hold only public files. The folder is excluded from backup: it can always be downloaded again.
- **Erase everything removes the folder too,** as [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema) asks of each new kind of stored data. The app is back to its bundle, and the coach's next start downloads again. The stored sequence is lost with it, so an old manifest could then be replayed by whoever controls the host (section 3), and old withdrawals are then covered only by the revision rule and its bound (section 4): a replayed withdrawal hides no form newer than itself, so a trade that the bundle has in a newer revision stays listed, while a trade that only the site has reinstated since can be hidden again until the app accepts a newer manifest. The same holds after a release discards a state whose key it dropped. The revisions of the bundle still keep every trade at least as new as the bundle.

### 7. A CV the person already made never changes

- **A refresh touches only its folder.** It has no port to the CVs.
- **A CV keeps the text it got.** The coach fills the CV once, and the CV keeps each line's text with its line id and source as plain strings ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md); the coach analysis of #718). Nothing in a saved CV is looked up in a form again. Only a new coach session, which the person starts, reads the current form.
- **A session left unfinished resumes with the current form of its trade.** The answers are kept by question, and a token means the same in every revision, so a kept answer still means what the person said. A question the new form no longer asks is dropped at the end, as the session already drops an answer that left its path; a new question is asked. A trade withdrawn meanwhile finishes like a trade with no CV: the answers as given and the template's summary ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md), amendment of 2026-11-29).

### 8. Publishing

- **The approved list is the only source.** `approved.json` on `main`, beside the bundled forms, records every approval (#866). It gains each form's revision, which the approval of a changed form raises, and the withdrawals, each approved like a form and taking the next revision of its trade. The bundle of a release is the approved set at that release's commit; the manifest is built from the approved set at the commit it names in `source`. So the bundle and the site never disagree about what was approved, only about when, and the revision rule (section 4) makes the newer one win in the app.
- **A publish is a step the owner runs, after the yes.** The yes is the merged pull request that adds the form and its entry to the approved list. Publishing is a second, separate act: on the owner's machine, `trade-cv publish --site <checkout of the site>` (in `Tools/TradeCVTool`):
  - refuses a working tree that is not clean or a commit that is not on `origin/main`, and names that commit in `source`;
  - checks what the build checks: every form on the approved list with its hash, every entry with its form, the strict reading, the token-key check against `main`'s catalog and `TokenKinds`, and the whole trade CV check (`faults(of:norms:)`) against the market's norm lists, where an error refuses; the device repeats all of it but the norm lists (section 5);
  - reads and verifies the manifest the site serves now, and refuses a changed form whose revision is not higher than the published one, a withdrawal whose revision is not one more than the trade's highest (section 4), and a published trade missing from the approved list unless the owner names it with `--withdraw <market>/<trade>`;
  - carries the entries of an older schema from the published manifest, unchanged, until the owner drops them;
  - shows what changes (forms added, changed and withdrawn), reads the private key as below, signs, and writes the forms and the new manifest into the site's checkout, removing the form files that neither the new nor the previous manifest names.

  `--check` does all of it except reading the key and signing, so a reviewer, a script or a pull request can run it. `trade-cv verify https://prestocv.app/trade-cvs/v1/` reads the live files with the same rules as the app, the checks of each form included; the owner runs it after the site's push.
- **Nothing can publish without the owner.** The private key is never in a file of a checkout, an environment variable, an argument, a CI secret or a scheduled job. Agents and CI never run `trade-cv keygen` or `trade-cv publish` and never hold the key; `--check` and `verify` need none. Where the owner keeps the keys is a question for the owner (Consequences).
- **How the tool handles the key.** `trade-cv keygen` and `trade-cv publish`:
  - read and write the private key only through `/dev/tty`, with echo off while it is typed or pasted, never through stdin, stdout, an argument or the environment;
  - refuse to run when stdin or stdout is not a terminal, so that no pipe, script or captured shell drives them or receives what they print;
  - turn off core dumps before the key is in memory (`RLIMIT_CORE` at 0; on Linux the process is also marked not dumpable, which also keeps other processes of the account from attaching to it), and hold the key in memory only for the signing;
  - never print the key twice: `publish` never prints it, and `keygen` shows the new private key once on `/dev/tty`, or writes it once to a file the owner names, created with mode 0600 and refused if it exists, for the owner to store in the password manager; it prints the key id and the public key, which are not secrets, for the app's code;
  - clear the clipboard after the key is pasted where the tool can (the Mac's pasteboard), and otherwise remind the owner to clear it.

  The owner runs both in a terminal that no agent reads: a terminal of the system, never a terminal panel inside an agent's app, whose screen the agent can read. The refusal of a stdin or stdout that is not a terminal keeps out an agent's own shell, not a terminal the agent can read; hence this rule.
- **The tool uses swift-crypto.** `Tools/TradeCVTool` gains its first outside package, swift-crypto (`Crypto`), pinned in its `Package.resolved`, to sign with Ed25519 and to hash on Linux, where the owner's machine runs it, and on a Mac. Why a dependency: Foundation offers neither on Linux, a signature is no place for hand-written cryptography, and swift-crypto is Apple's own package with CryptoKit's API, so the tool and the app share one format, and a fixture signed by the tool is verified by the app's CryptoKit adapter in its tests. The app gains no dependency.
- **The manifest's model is shared.** The tool encodes the manifest with the types of `TradeCVsUpdates` that the app decodes, so the two cannot drift apart. The approved list's reader moves from the tests of `TradeCVsBundled` into that target, so the tool and the build read it the same way.

### 9. Privacy

- **The project never receives, stores or uses the IP address.** Any download from any host shows the address to that host, a server of ours included; the app has no need of it and the project does not look at it. GitHub, as the host, sees it and keeps it for its own security.
- **What the app sends:** HTTPS GETs of the paths of section 1, the same for every device. There is no query, no cookie, no account and no identifier, and the system keeps no cache of the answers. The adapter sets the headers it sends: a fixed `User-Agent`, `PrestoCV`, with no version, and no language of the device. A refresh never depends on the person: not on their trade, their answers or the markets they used.
- **What the host receives:** GitHub, in the United States, receives the IP address, the time and the path of every request, and keeps the IP address in its logs for its security, with no fixed retention (Context); the paths are the same for everyone. The project receives no access log and keeps none. The privacy policy names the host and this transfer to the United States. A server of the project that serves these paths later keeps no per-request record of an IP address beyond answering it, only counts (#132).
- **What the app records:** the outcome of each refresh and of each form, as codes through the log ([ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md)), and so in the support record ([ADR 0043](0043-keep-a-bounded-record-of-the-log-for-support.md)): no URL and no address.
- **The texts to change before 1.2 is submitted:**
  - the privacy policy: "What the app sends" says that the app makes no network connections; it will say that the coach downloads the trade CVs from `prestocv.app`, served by GitHub in the United States, which receives the IP address, the time and the path of each request and keeps the IP address for its security, and what the app sends; its promise to ask before the app sends data anywhere is reworded to say that it covers data about the person (decided, Consequences);
  - the notes for App Review: "Network and data" says that the app makes no network requests of its own;
  - the App Privacy answers, "Data Not Collected": they stay (decided, Consequences);
  - the privacy manifest: no tracking domain, no new reason of a required-reason API (the store reads no file dates and uses no `UserDefaults`), and a collected data type only if the App Privacy answers change;
  - the listing's privacy paragraph, "PrestoCV never sends your CVs anywhere on its own", stays true.

### 10. Targets and edges

- **The ports.** `TradeCVsUpdates` declares what it needs ([R3](../rules.md#r3-ports-belong-to-the-consumer-adapters-live-in-their-own-targets)): a fetch of a path within a byte limit; the check of a signature and the SHA-256 of some bytes; the store of the downloaded set; the baseline (the bundled forms and their approved entries); and a clock. Each is `Sendable` and `async` where it touches the network or the disk, and lets a `CancellationError` through.
- **The network adapter lives in `TradeCVsUpdatesNetwork`,** Apple-only, because of CryptoKit and of the constrained-network flags of `URLSession`. It holds the fetcher, with its configuration (ephemeral; no cookies, no cache, no credentials; constrained networks refused; redirects refused; the timeouts and the byte limits above), and the CryptoKit check of signatures and hashes. The base URL and the keys come from the composition root.
- **The store lives in `TradeCVsUpdatesFiles`,** which builds and runs its tests on Linux; the file protection and the backup exclusion are under platform conditions there, as [R11](../rules.md#r11-platform-code-lives-only-in-adapters) allows in an adapter.
- **`TradeCVsBundled` implements the baseline port** beside its own `BundledTradeForms`.
- **The app.** The composition root builds the refresh and the merged set and gives the coach's port its implementation; it alone makes the fetcher and the store (R4; the checker's `infrastructureConstruction` lists their types). `PrestoCVWorkflowPorts` gains `TradeFormsRefreshing`, which the coach's view model calls at the coach's start and which logs and never throws. On iOS, `App/` runs the background task with SwiftUI's `backgroundTask(.appRefresh(_:))`, and `Platform/` asks for the next one through `BGTaskScheduler`; the target's `Info.plist` declares the task's identifier (`BGTaskSchedulerPermittedIdentifiers`) and the `fetch` background mode.
- **The rows `modules.md` will need.** Each row goes into `modules.md` in the code pull request that adds its target or edge, as the repository's guidelines ask of a new target or dependency; this pull request adds none, so it leaves `modules.md` unchanged.

  | Target | Change | Layer | Platforms | May import |
  |---|---|---|---|---|
  | `TradeCVsUpdates` | new, package `TradeCVs` | domain and application: the manifest and its envelope, the trust rule, the choice of forms, the checks of a form, the refresh, the merged set | iOS, macOS, Linux ✓, Android ✓ | `TradeCVs`, `TradeCoach`, Foundation |
  | `TradeCVsUpdatesFiles` | new, package `TradeCVs` | outbound adapter: the downloaded set on disk | iOS, macOS, Linux ✓ | `TradeCVsUpdates`, Foundation, Synchronization |
  | `TradeCVsUpdatesNetwork` | new, package `TradeCVs` | outbound adapter: the HTTPS fetch, the signature and the hash | iOS, macOS | `TradeCVsUpdates`, Foundation, CryptoKit, Synchronization |
  | `TradeCVsBundled` | adds an edge | outbound adapter | unchanged | adds `TradeCVsUpdates` |
  | `PrestoCVWorkflowPorts` | adds a port | app ports | unchanged | unchanged |
  | `PrestoCVComposition` | adds edges | composition root | unchanged | adds `TradeCVsUpdates`, `TradeCVsUpdatesFiles`, `TradeCVsUpdatesNetwork`, `TradeCVsBundled` |
  | `Platform/` | adds a framework | the app's platform shims | unchanged | adds BackgroundTasks |
  | `TradeCVPublishing` | new, `Tools/TradeCVTool` | tool library: the manifest built and checked from the approved list, through ports | tool | Foundation, `TradeCVs`, `TradeCoach`, `TradeCVsUpdates` |
  | `TradeCVEdge` | adds a package | tool edge: signing, hashing, the key read from `/dev/tty`, the terminal checks and the core-dump limit | tool | adds `Crypto` |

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
  - One wrong form, published by mistake or with a leaked key, stops only its own trade, and the device refuses it on every check that needs no norm list.
- **Harder.**
  - The app makes its first network requests of its own, although the coach itself still works with none: the privacy policy names the host and the transfer to the United States, and the notes for App Review change, before 1.2; the App Privacy answer stays "Data Not Collected" and there is no consent step (decided below).
  - The owner keeps two private keys safe, the active one and the next one, with a copy of each away from the machine, and pastes one at each publish, in a terminal no agent reads. A leaked key is dropped only by an app release: until people update, it signs for their app versions within the checks of the device, and can keep the owner's manifests out with a huge sequence. Losing both keys means an app release with new keys, and until people update, their apps keep the last set they had.
  - A phone that never updates trusts a leaked key until its download date passes (section 3), and then gets only its bundle.
  - Whoever controls the host can freeze updates unseen (section 3); accepted, because the app keeps approved content and its bundle.
  - A signed form that fails a check of the device is skipped by every device until a corrected one is published; the typed outcome in the support record names it, and `trade-cv verify` runs the same checks.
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
  - the pure rules, on Linux with test doubles: a manifest over its limit, an unknown key in the envelope or the payload, a key id, market, trade or hash off its pattern, a signature by a key not on the list ignored, a manifest with none on the list refused, a bad signature, a downgrade, an equal sequence with another payload, a stored state signed by a key the release dropped discarded with its sequence, an entry of an unknown market or schema skipped, no request after the release's download date, a form with an unknown token not downloaded and the bundled one kept, a trade listed only by the bundle, the revision rule against the bundle, an equal revision with another hash, a withdrawal and a newer form after it, a withdrawal beyond its bound skipped, a form equal to the bundled one not fetched, and every URL built from validated components;
  - the checks of a form on the device: each kind of fault the device runs refuses a form, `onlyGendered` and `normNotOnList` do not, and the set of kinds is pinned against `Fault.Kind`, so a new kind is a decision;
  - the refresh: a form that fails each check skipped, set aside or fetched again as section 5 says, its trade keeping its earlier form and the others switching; a partial download, the byte limits counted as the bytes arrive, no connection, a constrained network, a redirect, a cancellation at each step, one refresh at a time, the first launch with only the bundle, and no request before the coach is used;
  - the fallback at run time: a downloaded form on which the coach or the filler fails gives way to the earlier good download, then the bundled form, or its trade is hidden when there is neither, and its hash is set aside;
  - the store, on Linux in temporary folders: the atomic switch with a stop before and after the rename, the forms no longer named removed, a kept form of an earlier manifest, a stored form whose hash changed, a state that does not read, a state whose key the list no longer has, the erase, the backup exclusion and the protection where they apply;
  - a CV made before a refresh that changes its trade's form stays byte for byte the same, and a session left open resumes with the new form;
  - the network adapter, on the Mac against a server on the machine: the headers it sends (a fixed agent, no language, no cookie), the refusal of a redirect, the limit counted after decompression, and its configuration (constrained networks refused, no cache, no cookies) with the mapping of a constrained failure to its code;
  - the CryptoKit adapter verifies a fixture manifest signed by the tool with a key made for the test, whose private half is not kept (ADR 0041); the tool's tests make their own keys when they run;
  - the token-key check covers every token of `TokenKinds`;
  - the publishing rules of section 8, each on fixtures, and `--check` in the tool's tests; the key handling through its seams: a stdin or stdout that is not a terminal refused, the key read only from the terminal port, the core-dump limit set before the read, the key file created with mode 0600 and refused when it exists, and no output of `publish` holding the key.
- **Follow-ups.** [R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary) gains the downloaded manifest and forms as untrusted input, entering through the refresh only; `approved.json` gains the revisions and the withdrawals; `TokenKinds` gains the roles and employer types; `modules.md` gets the rows of section 10, and `rules.json` and the security areas change, each in the code pull request that needs it.
- **Defaults the owner may change.** Each was an open question of the first draft and is decided with the recommended option: the app downloads every market (section 5); the first request happens at the coach's first start (section 5); a manifest may withdraw a trade, by an explicit withdrawal the owner approves, within the bound of section 4; and the host is GitHub Pages now (section 1). The options they were weighed against are under Alternatives considered.
- **Decided by the owner on 20 December 2026.**
  - **The App Privacy answer stays "Data Not Collected":** the request carries nothing about the person, the project can access nothing it carries, and GitHub keeps the address for its own security, not for the app.
  - **No consent step.** The privacy policy's promise to ask before the app sends data anywhere is reworded before 1.2 to say that it covers data about the person, and the policy says that the coach downloads public trade CVs from `prestocv.app`, served by GitHub in the United States, which receives the IP address, the time and the path.
  - **The two private keys live in the owner's password manager,** each with a copy kept away from the machine: the owner pastes the key into `trade-cv publish` in a terminal no agent reads, with the custody rules of section 8, and no file holds it.
- **Left for the owner:** accepting this ADR; no open question remains.

## Alternatives considered

- **One manifest per market, and only the markets the person uses.** Smaller downloads, but each request names the person's market, and seven manifests mean seven sequences to keep. One manifest of every market reveals nothing beyond the IP address, and costs about 0.6 MB once, then only what changes (a default the owner may change, section 5).
- **The form of the person's trade only.** Refused by the owner: the request would say which trade the person picked.
- **The first request at the first launch.** Corrections would arrive before the coach is opened, for everyone, but a person who never uses the coach would reach the network too.
- **HTTPS alone, with no signature.** Then whoever controls the host, the site's repository, the DNS or a cache controls what the coach proposes. The signature adds a key that only the owner holds.
- **Letting a manifest change the keys** (the first draft: a signature by a newer key retired the older keys and started the sequence again). It let the owner leave a leaked key without a release, but a leaked next key would have let a thief retire the owner's active key, for good, on every device that took its manifest. Keys fixed by the release have no such hole; a leak costs a release instead.
- **Pinning the site's certificate.** It breaks at each renewal and at each change of host, and the signature already protects the content.
- **A detached signature file.** A second request, and a cache can serve a new manifest with an old signature, which fails until both agree. The envelope is one file.
- **Signing a canonical form of the JSON.** There is no canonical JSON in Foundation, and every encoder would have to agree on it. Signing the payload's bytes needs none.
- **The lowest app version, or a catalog version, per form.** The publishing step would have to know which tokens each released version knows, from that version's code. The app already knows its own tokens, and a token never changes its meaning, so the vocabulary in the entry is enough.
- **An expiry date in the manifest, or the whole of The Update Framework.** An app that cannot refresh keeps approved content anyway, so an expiry adds a failure and no safety, and the freeze it would reveal is accepted (section 3); TUF's roles and threshold signatures are more machinery than one owner with two keys needs.
- **ECDSA on P-256.** Also in CryptoKit and swift-crypto, but its signatures need a random number at each signing and come in two encodings; Ed25519 has neither problem.
- **Hand-written Ed25519, or an outside tool (`openssl`, `minisign`, `ssh-keygen`).** Cryptography written for one project is the riskiest code it could hold, and an outside command would leave Swift and add a tool to install on each machine.
- **swift-crypto in the app too.** It would let the verification run in Linux tests, but it adds a package to the app for what CryptoKit already does; the shared fixture covers the agreement of the two.
- **A signing job in CI, or on a schedule.** The key would live in a CI secret, and a publish could happen without the owner, which the owner ruled out. GitHub Actions also stays off for this repository.
- **The private key in a file of the secrets bundle (ADR 0041).** Any process of the owner's account could sign, a scripted one included; the owner decided on the password manager.
- **The planned server now** (#132). It costs money and attention before it is needed; static files do the same job for free, and the server can take the same paths later.
- **Cloudflare Pages now.** No traffic limit, but one more service to set up and watch before the traffic needs it; it stays the way out, by a DNS change (Consequences, cost).
- **Serving from `raw.githubusercontent.com` or from the data repository's own Pages.** Not the project's domain: moving would need an app change. One domain for the site and the files keeps the exit open.
- **Conditional requests with an `ETag`.** A server can use an `ETag` to tell devices apart, so the app sends none; a check costs about 10 KB without it.
- **Silent push notifications to start a refresh.** They need a server and a device token, an identifier for each device.
- **A background `URLSession` download.** Made for large files that outlive the app; these are small, and a refresh within the background task's half-minute is simpler.
- **Keeping the set in `Caches`.** The system may empty it at any time, and the stored sequence with it; Application Support, excluded from backup, keeps both.
- **Failing the whole refresh on one bad form** (the first draft). It kept each refresh one publish, but one wrong form, published by mistake or with a leaked key, would have stopped every correction of every market; the revision rule already mixes forms of different origins safely.
- **Leaving the trade CV check to the publish alone** (the first draft). A form signed by mistake past the tool, or with a leaked key, would reach the coach checked only for its reading and its tokens. Every kind of fault but one needs only the form, and `TradeCVs` is already in the app, so the device runs them.
- **Carrying the norm lists in the app, to run the whole check there.** They are official lists read on their own dates, which would need their own updates; a norm a form names stays a line the person confirms, and the publish checks it.
- **No withdrawals.** Only corrections would travel online, and a wrong form would stay until a corrected one is published or the next release.
- **A withdrawal at any revision.** A wrong number, or a thief's, would hide the trade until a form of a higher revision existed, past the bundles of later releases (section 4).
- **Asking the person before the first download, or a switch in Settings.** The request sends nothing about the person, so the owner decided on no consent step.
- **Declaring a data type for the address GitHub keeps.** The owner decided that "Data Not Collected" stays: the project can access nothing the request carries.
- **Device authentication (App Attest, planned for the Swift server's AI calls, #132).** Rejected for these downloads: the files are public and the same for everyone, authentication would send a per-device token that identifies the install, and it needs a server. The integrity comes from the signature instead.
- **A minimum app version in the manifest, or a count of releases, for the end of downloads.** The first is signed by the key that may have leaked; the second needs the app to learn of newer releases. A date fixed in each release has neither problem (section 3).
