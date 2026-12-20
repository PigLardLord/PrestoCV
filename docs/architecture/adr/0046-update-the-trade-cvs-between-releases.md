# 0046. Update the trade CVs between releases

- **Status:** Proposed
- **Date:** 2026-12-20
- **Related:** issue #868 (this decision, in 1.2), #866 and its pull request #867 (the bundled forms, the approved list and the token-key check, which become the baseline), #230 (the same pattern for the skill packs), #507 (the trade CVs), #718 and #719 (the coach), #132 (the planned server); [ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md) (completed by this one), [ADR 0041](0041-keep-secrets-out-of-the-repository.md), [ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md), [ADR 0043](0043-keep-a-bounded-record-of-the-log-for-support.md), [ADR 0039](0039-keep-long-work-off-the-main-actor.md), [ADR 0045](0045-give-every-entry-of-a-cv-an-id-and-store-it-in-schema-2.md), [ADR 0024](0024-run-apple-ci-and-releases-on-xcode-cloud.md), [ADR 0029](0029-check-pull-requests-on-the-mac-mini.md), [ADR 0026](0026-keep-the-core-portable-to-android.md), [ADR 0002](0002-cvpdfexporter-standalone-and-portable.md); [R3](../rules.md#r3-ports-belong-to-the-consumer-adapters-live-in-their-own-targets), [R4](../rules.md#r4-one-composition-root), [R7](../rules.md#r7-errors-are-typed-per-context-and-translated-at-the-boundary), [R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary), [R11](../rules.md#r11-platform-code-lives-only-in-adapters), [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema), [R13](../rules.md#r13-localisation-happens-at-the-edges), [R17](../rules.md#r17-dependencies-come-in-through-the-initialiser), [R18](../rules.md#r18-pure-targets-stay-portable-to-android), [R19](../rules.md#r19-long-work-never-runs-on-the-main-actor)

## Context

- **The trade CVs ship inside the app.** Version 1.2 brings the CVs of 20 trades in 7 markets ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md)). #866 (pull request #867, in review) bundles them in `TradeCVsBundled` with `approved.json`, the SHA-256 of each form the owner approved, and tests that refuse a form not on it or a token with no words in an app language. A correction waits for a release; on 2026-12-20 the owner decided (#868) that approved trade CVs reach the app without one.
- **The app makes no network request of its own today,** as its privacy texts say ([store listing](../../release/store-listing.md)).
- **Apple-hosted asset packs** (read on 2026-12-20: [Downloading](https://developer.apple.com/documentation/backgroundassets/downloading-apple-hosted-asset-packs), [Overview](https://developer.apple.com/help/app-store-connect/manage-asset-packs/overview-of-apple-hosted-asset-packs/), [Submit](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-apple-hosted-asset-packs/), [Size limits](https://developer.apple.com/help/app-store-connect/reference/app-uploads/apple-hosted-asset-pack-size-limits/), [Uploading](https://developer.apple.com/documentation/appstoreconnectapi/managing-apple-hosted-background-assets)):
  - for apps on TestFlight and the App Store that target iOS 26 and macOS 26 or later; free with the membership, up to 200 GB and 200 packs per app record; archiving a pack removes all its versions;
  - each upload of a pack id is a new version, which passes App Review before external TestFlight or the App Store and then replaces the earlier one for every user; a submission holds up to ten packs; uploading needs the role Account Holder, Admin, App Manager or Developer, submitting one of the first three;
  - Apple's App Privacy guidance: "You are not responsible for disclosing data collected by Apple" ([App privacy details](https://developer.apple.com/app-store/app-privacy-details/)).
- **Where agents work:** on the owner's desktop and the Mac mini ([ADR 0029](0029-check-pull-requests-on-the-mac-mini.md)); they upload TestFlight builds with the project's App Store Connect key, of role App Manager. The owner's iPhone, and a macOS account on the owner's MacBook that agents never use, run none of them.
- **The owner's decisions (2026-12-20),** cited below by number:
  - **D1.** The channel is Apple-hosted asset packs, on iOS and macOS; an own host is a later route.
  - **D2.** Only forms the owner approved are published, never automatically, and only the owner signs.
  - **D3.** The signing key is a non-exportable Secure Enclave key on the owner's iPhone, in a small signing app; the payload goes in and the signature comes out by AirDrop.
  - **D4.** Recovery is a paper key, pinned in the app, that signs only root messages.
  - **D5.** The App Privacy answer stays "Data Not Collected"; no consent step; no device authentication.
  - **D6.** Each App Review submission of a pack needs the owner's explicit yes.
  - **D7.** The question words stay in the app's catalog; the app downloads every market, never one trade, and sends nothing about the person; the bundled forms stay the baseline; hosting is free first ([vision](../../product/vision.md), principle 7); our code is Swift.

## Decision

### 1. The channel: one Apple-hosted pack, updated in place

- **One non-essential pack** holds `manifest.json`, the signed manifest of every market (section 2), `forms/<sha256>.json`, each form it names, and `root/<epoch>.json`, every root message of its generation (section 3). Its policy is `onDemand`, its platforms iOS and macOS, its files the same for everyone.
- **One id, a new version per publish:** `trade-cvs-f<format>-r<generation>`, such as `trade-cvs-f1-r1`, for the manifest's format and the recovery key's generation (section 3). Not an id per publish: Apple allows 200 packs per app and does not say that archiving frees one, so weekly publishes would use them up in four years; and one id leaves no candidates for bogus higher ids to crowd. The app trusts the signed manifest inside, never the id or Apple's version.
- **Taking it:** `checkForUpdates()` and `assetPack(withID:)`; nothing more when the `version` is the one taken last or `downloadSize` is over its limit; else `ensureLocalAvailability(of:)`. Each file is read by a path built from validated parts, at most its limit plus one byte, so a larger one is refused unparsed; what passes is copied into the app's store (section 6), and the pack is removed. A file changed meanwhile fails its hash and is taken again.
- **The project adds** a downloader extension from Apple's template with no code of ours (no `shouldDownload(_:)`), App Groups on the app and the extension, and the `Info.plist` keys `BAAppGroupID`, `BAHasManagedAssetPacks` and `BAUsesAppleHosting`.
- **A format an older app cannot read** is a new format, in a pack of its own id; within a format the reading is strict.
- **An own host** is a separate decision: the same files and trust rules, behind a second adapter of the same port.

### 2. The manifest and its signature

- **The envelope:**

  ```json
  { "payload": "{\"format\":1,\"epoch\":1,\"version\":12, … }", "key": "<key id>", "signature": "<base64 of 64 bytes>" }
  ```

  The payload is the manifest's JSON as a string; its signature is checked over its exact bytes before it is parsed, so no canonical JSON is needed and the parser never reads unsigned text. One signature: a change of signing key goes through a root message (section 3).
- **The signed bytes** are `PrestoCV trade CVs v1`, a line feed and the payload's UTF-8 bytes (`PrestoCV trade CVs root v1` for a root message). The **fingerprint**, the manifest's identity, is their SHA-256 in lowercase hexadecimal, shown to a person in groups of four.
- **The payload:**

  ```json
  {
    "format": 1, "epoch": 1, "version": 12,
    "previous": "<the fingerprint of version 11>",
    "source": "<the commit of main it was rebuilt from>",
    "forms": [{ "market": "it-IT", "trade": "cook", "revision": 3, "schema": 2, "minimumBuild": 120,
                "sha256": "<64 lowercase hex>", "bytes": 32423 }],
    "withdrawn": [{ "sha256": "<64 lowercase hex>", "reason": "wrongContent" }]
  }
  ```

  - `version` counts the epoch's manifests from 1; `previous` is the fingerprint of the epoch's previous manifest, and JSON `null` for version 1: each signing key starts its own chain (section 3).
  - `revision` grows with each approved change of a trade's form in a market, and never changes bytes; `minimumBuild` is the lowest app build that may use the form; one entry per market, trade and schema, so that versions reading an older schema keep a form.
  - `withdrawn` lists hashes never to be used again, with a reason from a closed list in code (`wrongContent`, `outdatedNorm`, `other`; an unknown one reads as `other`); a withdrawal stays in every later manifest.
  - Nothing in the payload names a signing key.
- **ECDSA on P-256 with SHA-256,** which the Secure Enclave keeps and CryptoKit and swift-crypto verify, as raw 64 bytes (r, s). A key's **fingerprint** is the SHA-256 of its 65-byte X9.63 public key, the 64 hexadecimal digits a person compares; its id, their first 16, only labels an envelope. The random number of a signature comes from the Secure Enclave or OpenSSL, never our code; a signature can be altered into another valid one, so none serves as an identity.
- **Limits,** pinned by a test and checked before parsing by the device, the bundle's test, the signing app and the tool, each above the most the rules allow: a form 128 KiB, exactly its `bytes`; a manifest 512 KiB, for 1,000 forms (32 MiB together) and 1,000 withdrawals, 412 KiB at their longest; a root message 256 KiB, for a `stop` with 1,000 withdrawals (127 KiB), and 32 in a pack; a pack 48 MiB (40.5 MiB at most); the store 96 MiB (two sets of forms during a switch, two state files). Today: 140 forms of 32 to 46 KB, 0.6 MB compressed (measured on 2026-12-20).

### 3. Trust

- **The app pins** ([R4](../rules.md#r4-one-composition-root), [R17](../rules.md#r17-dependencies-come-in-through-the-initialiser)), none of it secret: the recovery public key and its generation, its release's epoch, and that epoch's signing public key. A release is cut only when its newest root message is a `key` and its bundled manifest is of that epoch, which its check verifies.
- **The signing key** (D3) is made by the signing app (section 8) in the Secure Enclave of the owner's iPhone alone, with `privateKeyUsage` and `biometryCurrentSet`: only the face enrolled when it was made can sign, not a passcode seen over the owner's shoulder (which `userPresence` would allow); a new Face ID enrolment ends the key (row 5 below).
- **Root messages,** in an envelope like a manifest's, signed by the recovery key (D4, section 8):

  ```json
  { "format": 1, "epoch": 2, "action": "key", "key": { "id": "<key id>", "publicKey": "<base64 of 65 bytes>" } }
  { "format": 1, "epoch": 3, "action": "stop", "withdrawn": [{ "sha256": "<64 lowercase hex>", "reason": "other" }] }
  ```

  One chain per generation, which the pack holds whole: `root/1.json` is the first signing key's `key`, and each later message raises the epoch by exactly one, so an exposed recovery key cannot move a device to the highest epoch at once. Every change of signing key is a `key`, naming a key no earlier message named; a `stop` carries every withdrawal of `approved.json`.
- **A device's trust state:** its generation; the root messages above its release's epoch, which give its epoch (the higher of theirs and its release's) and its key; the manifest it accepted; and its **floor**, the highest (epoch, version) it accepted, epoch first, with version 0 for an epoch with no manifest, never below the bundle's. The **withdrawals it knows** are the bundle's, every held `stop`'s and the accepted manifest's.
- **States and events.** This table holds every rule on epochs, versions and keys; sections 2, 6 and 8 refer to it.

  | State or event | The device | The signing app | Limits; failure |
  |---|---|---|---|
  | **1. Bootstrap:** a fresh install; the first manifest ever | Its pins; the bundled manifest, read strictly (section 4); the bundle's floor and withdrawals. The first manifest ever: epoch 1, version 1, `previous` `null`. | Signs with a key only after importing the `key` naming it, checked with its pinned recovery key; that key's first manifest: version 1, `previous` `null`, against an empty set. | A failing bundle is not released (section 4). |
  | **2. Publish** | A manifest of its epoch, by its key, above its floor (an equal one byte for byte). | Its key's epoch, its last `version` plus one, its last fingerprint as `previous`. | Section 2's limits. A failing manifest is refused whole; a failing form alone is skipped (section 5). |
  | **3. Planned key change:** a `key`, one epoch up | The `key` with the pack's manifest of that epoch, at any version, in one switch that drops the downloads it does not name. | A new key, as in row 1. | Without a passing manifest, nothing changes until a pack brings both. |
  | **4. `stop`, and the restart** | A `stop` at once, alone: downloads are dropped, the bundle stays less the withdrawals it knows. No manifest until a `key` one epoch up, as in row 3. | Nothing more from the stopped key; the restart is a new key. | Up to 1,000 withdrawals; the pack holds no manifest until the `key`. |
  | **5. A phone lost, stolen, reset or replaced, a changed Face ID; a suspected misuse** (a mistaken signature, a tampered signing app, coercion) | Row 3, after a `stop` when misuse is suspected. | No trusted baseline: the last published manifest may be the misused one, and any copy reaching the new phone passed where agents run. The new key starts empty, so each form is read whole once; a recovery manifest may list only those read so far, the rest falling back to the bundle. | The owner checks the new key's fingerprint before signing its `key` (section 8). |
  | **6. Catch-up:** missed publishes or epochs | The root messages above its epoch, in order, each verified and one epoch up; each `stop` at once; the `key`s after the last `stop` only with the pack's manifest of the last `key`'s epoch, at any version. The newest manifest replaces any missed. | — | At most 32 root messages. The chain ends at the first failing or missing message: the `stop`s before it apply, the `key`s wait. |
  | **7. A stored state corrupted or unreadable** | The newest state file that verifies and is not below the keychain's floor (section 6), never an older copy. With none: the bundle less the bundle's and the keychain item's withdrawals, the only ones it knows, until a refresh rebuilds the state from the pack, never below that floor. | — | A typed error; the refresh comes at the coach's next start or background task. |
  | **8. A release with a new recovery key** (the paper one lost or exposed, or the 32 root messages used up) | A new generation and pack id: the old state and keychain item are dropped, and the device starts as in row 1. | Rebuilt with the new recovery key; its key is named by the new chain's `root/1.json`. | Older app versions keep the old pack. |

- **The checks, in order** ([R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary)): the pack's size; each root message's size, envelope, recovery signature and payload (`format` 1, `epoch` the next, `action` `key` or `stop`, a 65-byte public key on the curve matching its id); the manifest's size, envelope (key id `^[0-9a-f]{16}$`, a 64-byte signature) and signature by the epoch's key; then its payload: `format` 1; `epoch` and `version` as the table says; `version`, `revision`, `schema`, `minimumBuild` whole numbers from 1 to 2⁵³−1; `market` `^[a-z]{2}-[A-Z]{2}$`; `trade` `^[a-z0-9-]{1,64}$`; `sha256` `^[0-9a-f]{64}$`; `previous` `null` exactly when `version` is 1, else `^[0-9a-f]{64}$`; `source` `^[0-9a-f]{40}$`; `reason` `^[a-zA-Z]{1,32}$`; sizes from 1 to the form limit; no market, trade and schema twice, no hash withdrawn twice. An unknown key, or a key twice in one object (which Foundation's decoders let through), is refused. A payload that breaks a rule is refused whole; an entry of a market or schema this version does not know, matching the patterns, is skipped.
- **No going back per entry.** Per market, trade and schema the device keeps the highest revision and its hash, from the accepted manifest and the bundle's; an entry with a lower revision, or the same one with another hash, is refused like a failing form (section 5).
- **No expiry:** it would fail phones that cannot refresh. A freeze remains, since whoever controls the channel can stop publishing with no key at all; it is accepted, as the app keeps approved content and each release brings newer forms.
- **A misused signing key** can, until a root message arrives and only through a pack App Review approved, publish forms that pass every check but say something false in plain words, withdraw forms, and publish a huge version. A `stop` undoes all three; every line the coach fills stays a proposal the person confirms.

### 4. Which form an app version uses

- **An entry is usable** when this version reads its schema, its build is at least `minimumBuild` (for what tokens cannot say, such as a needed fix of the filler), it knows every token of the form, the form passes section 5, and its hash is not withdrawn.
- **Tokens.** `TokenKinds` in `TradeCoach`, which lists the flags and slots the app asks, gains the roles and employer types, so the vocabulary is a closed list in code and the token-key check covers all of it. A token keeps its meaning for ever.
- **The bundle carries a signed manifest,** beside its forms named by hash, and uses only the forms it names; it replaces #866's list of hashes in the app. Tests and the release check verify its signature; the device reads it with the same strict reader without checking it again, since it comes inside the app Apple signed.
- **The current manifest** is the newer, by (epoch, version), of the accepted download and the bundled one. Per market and trade the app takes the first of: its usable entry with the highest schema it reads; the trade's earlier good download; the bundled form. A trade is hidden only when none is left, so one the manifest does not list keeps what it had.
- **A withdrawal overrides every fallback,** bundled forms included; the owner approves each like a form.
- **A form whose hash equals a bundled one is read from the bundle.**
- **The coach reads forms through its own port** (#718), which the composition root implements with the merged set. A downloaded form on which the coach or the filler fails is reported through it, logged with a typed code and set aside by hash, and its trade falls back as above.

### 5. Refresh and the checks on the device

- **Nothing before the coach is used;** its first start starts the first refresh. Then **automatically, about once a day,** with no question and no notice: through a `BGAppRefreshTask` on iOS, asked for 24 hours after each check; and at a start of the coach when the last success is over a day old and no attempt was made in the last hour, without making the coach wait.
- **Every market, whole** (D7). **Low Data Mode is respected:** no download on a constrained path (Network framework); cellular is allowed. **Bounded:** 25 seconds in the background task, cancelled when it expires; off the main actor ([R19](../rules.md#r19-long-work-never-runs-on-the-main-actor)); one refresh at a time.
- **Every form is checked before use:** its size and SHA-256; a strict reading by `TradeCV.decoded(from:)`, with its entry's trade, market and schema; every token known; and `faults(of:norms:)` with the norm lists the app bundles, every fault refusing it but the warning `onlyGendered`. So `normNotOnList` runs on the device, and a form naming a norm this release's list lacks waits for the release that bundles it.
- **The text rule,** a new fault kind in `Check.swift`, so that the tool, the bundle's test, the signing app and the device refuse the same forms. It reads the texts a form writes itself: the trade's names and aliases, and the wordings of summary sentences, roles and skills (norm names and titles must equal the bundled list's).
  - Unicode NFC: a text NFC would change is refused, never normalised (standard library only, [R18](../rules.md#r18-pure-targets-stay-portable-to-android)).
  - Only letters of the market's scripts (a closed list per market in code: Latin for today's seven), digits, the space, French typography's no-break spaces and a closed list of the markets' punctuation in code: no control, format (bidirectional, zero-width), private-use or unassigned character, no `<`, `>`, `\` or backtick.
  - No address: no `@`, `://` or `www.`, and no dot between two letters or digits, which catches bare domains such as `jobs-example.com` and `jobs2.com`; in the 48 Italian forms of #507's rounds such dots appear only in norm names (`D.Lgs.`) and sources, which this rule does not read (checked on 2026-12-20).
  - A wording has at most 300 characters, a trade's name 48 (`ShortName.longest`).
- **A line's `source`,** never shown, matches its origin's pattern: `http://data.europa.eu/esco/(occupation|skill)/` and a UUID for ESCO; `https://www.onetonline.org/link/summary/` and `\d{2}-\d{4}\.\d{2}` for O*NET; `[A-N]\d{4}` for ROME; `[a-z][a-z0-9-]{0,31}` for `model` and `written`.
- **What the checks stop:** structure, sizes, scripts, links, hidden characters, unknown tokens and norms; not a false claim in plain words, such as an invented qualification in lower case. That is for the owner's review of each form's expert panel and filled examples before signing (section 8), and for the person, who confirms every line.
- **The outcome is per form,** since each form is approved and signed alone: a failing form is skipped and logged with a typed outcome naming its market, trade and check, and its trade keeps what it had. A form that matches its hash and fails a later check is set aside; a missing file, or bytes off their hash, is taken again from the next pack.
- **Atomic switch:** new forms first, named by hash; then the state, by atomic rename, and the keychain item (section 6); then the forms no longer named are removed. A failed refresh keeps what the app had; each outcome is a typed code ([R7](../rules.md#r7-errors-are-typed-per-context-and-translated-at-the-boundary)), and a `CancellationError` passes through unchanged.
- **The set in use changes only between coach sessions.**

### 6. Where the downloaded set is stored

- **`TradeCVs/` under Application Support,** away from the CVs, the support record and the app group, its path from the composition root; not `Caches`, which the system may empty. Excluded from backup; protected until the first unlock (`completeUntilFirstUserAuthentication`) so that a background refresh can write.
- **It holds** the forms, named by hash, and a state, versioned and read strictly ([R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema)): the root messages, the envelope of the accepted manifest, the hashes set aside, Apple's version taken last, and the times of the last check and success, from the injected clock. Epoch, key, floors and withdrawals are derived from the signed messages, never stored bare in it; at each load every envelope is verified again, and each form is hashed when read.
- **The floor, apart from the files:** a keychain item, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, never synchronised, holds the generation, the floor and the known withdrawals that name a bundled form (at most 1,000, 32 KB). It is written after each state, and raised by a load that finds a newer state that verifies; row 7 of section 3's table says how a load uses it.
- **The app's sandbox is the boundary:** whoever can write the container can change the app, so these checks catch corruption, not an attacker. The state is written in turn to two files, each by atomic rename.
- **Erasing the person's data leaves the folder and the item alone:** nothing in them is theirs, so an erase path would be code for nothing.

### 7. A CV the person already made never changes

- **A refresh has no port to the CVs.** A CV keeps each line's text ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md)); only a new coach session reads the current form.
- **The CV records its form's hash** (an optional field of schema 2, [ADR 0045](0045-give-every-entry-of-a-cv-an-id-and-store-it-in-schema-2.md)); when that hash is withdrawn, the CV's screen may show a note inviting the person to reread it.
- **An unfinished session resumes with the current form.** When its hash changed, an answer whose question, choices or conditions changed, or whose choice the form words differently (a role's name, which `CoachResult` reads from the form), is asked again with the earlier answer proposed, never resolved silently. Before filling, the session checks that its form is not withdrawn; if it is, with no other, it finishes like a trade with no CV.

### 8. Publishing and signing

- **`approved.json` on `main` is the only source** (#866); it gains each form's revision and `minimumBuild`, and the withdrawals. A release bundles the approved set at its commit with its signed manifest; forms are named by hash, so a new one lands beside the one it replaces.
- **A publish:**
  1. **The content pull request** adds a form and its entry, or a withdrawal; `trade-cv manifest --check` prints the change. The owner reads each changed form's expert panel and filled examples; the owner's yes is the merge (D2).
  2. **The rebuild.** `trade-cv manifest build` writes from the merged commit the payload (`version` and `previous` as section 3's table says, keys in a fixed order, no spaces) and the **signing file**: the payload with every listed form the epoch's key has not signed, every one for a new key. Its fingerprint is posted on the pull request; the file goes to the phone by AirDrop.
  3. **The signature.** The signing app reads the file strictly, hashes every form against its entry, finds every listed form in the file or its last signed set, and runs the text rule on each, so that what it shows is what the bytes say. It accepts only what rows 1 and 2 of section 3's table allow. Its screen shows the change against its last signed set, empty for a new key: each changed form's lines added, removed and changed, in wording and conditions, a new form whole, each withdrawal. The owner reads it, compares the fingerprint with the pull request's as a second check, and signs with Face ID; the signature returns by AirDrop.
  4. **The signature pull request.** `trade-cv manifest attach` builds the envelope, refusing a signature the epoch's key does not verify or a payload that is not the rebuild of its `source` (the pull request's checks repeat both), and commits it, removing the bundled forms it no longer names.
  5. **The pack.** `trade-cv pack` lays it out from `main`, checks it with the device's rules and runs `ba-package`; it is uploaded with the project's key ([ADR 0041](0041-keep-secrets-out-of-the-repository.md)), tried on internal TestFlight, and submitted with the owner's yes (D6); App Review is a second look after the signature.
- **The signature is the content authority.** Agents and CI run `manifest`, `attach`, `pack` and `verify`, which need no key. The agents' key has the App Manager role, which can submit, but a pack the owner did not sign changes nothing on a phone: the yes per submission is a process rule. A Developer-role key, which cannot submit, is a hardening the owner can make later.
- **The signing app,** `Tools/TradeCVSigner`, an iOS app with its own Xcode project and bundle id:
  - pins the recovery public key and generation; holds one key at a time, a new one, made when the owner asks, deleting the old; shows its fingerprint in groups of four, and signs with it only after importing the `key` naming it (row 1);
  - signs as step 3 says, each signature with a fresh `LAContext`, so one Face ID signs one payload, and keeps what it signed as its last set;
  - imports only SwiftUI, CryptoKit, LocalAuthentication, Foundation, `TradeCVs` and `TradeCVsUpdates`, with no network request, outside package or build script, which source checks hold.
- **Nothing trusted is built where agents run.** The owner builds the signing app in the MacBook account agents never use, from a fresh clone at a reviewed commit whose hash the owner checks against the merged pull request, and installs it with Xcode and development signing, never through TestFlight. Its code gets the full review, the final gate included.
- **Its lifecycle.** The key's wrapped representation (`dataRepresentation`, usable only by this phone's Secure Enclave) is kept in the keychain, `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly`. A development profile lasts a year; before it ends, the owner installs the app again over itself, same team and bundle id, which keeps the item. The key is lost with the app deleted (iOS does not promise to keep its keychain items), a new team or bundle id, a new phone, the passcode removed, or a changed Face ID enrolment; each needs a new key (row 5), as the app's first screen says.
- **The recovery key (D4) uses standard tools,** never a binary of ours, which, built where agents run, could print a predictable key: OpenSSL 3 on a live Linux image checked against its signed checksums, started with no network, its files in memory. The commands are in the [recovery key runbook](../../maintainers/trade-cv-recovery-key.md); the rules:
  - the paper, in two places and never typed into a networked machine, holds the private key's 32 bytes and the public key's fingerprint; a key rebuilt from it is used only when its fingerprint matches the paper and the pin;
  - the owner reads each payload of `trade-cv root prepare` on the offline machine before signing; for a `key`, the fingerprint OpenSSL computes from its public key must equal the signing app's, all 64 digits;
  - `trade-cv root attach` converts OpenSSL's DER signature to raw (r, s), refusing a DER that is not strict (one sequence of two minimal positive integers, nothing after), verifies it with the pinned recovery key and makes the envelope.
- **The monitor.** `trade-cv verify <pack folder>` reads a pack with the device's rules; the owner runs it before each submission, until a scheduled check without a secret exists.
- **The tool uses swift-crypto** (`Crypto`, Apple's package with CryptoKit's API, pinned) to verify and hash on Linux, where Foundation has neither; the app gains no dependency. The tool encodes with the types of `TradeCVsUpdates` that the app and the signing app decode, and the approved list's reader moves there.

### 9. Privacy

- **The project receives nothing:** no server of ours is in the path, no log, no count. So "Data Not Collected" stays true with no consent step (D5); Apple's guidance leaves its own handling outside the developer's answers.
- **The app sends nothing about the person.** It asks the system for the app's pack, the same for every device, with no query, cookie, account or identifier of ours; nothing depends on the person's trade, answers or markets. Apple handles the download under its own privacy policy and may see the device's IP address and Apple Account, as for the app's updates.
- **No device authentication** (D5): App Attest would send a key id that identifies the installation and needs a server; the files are public and signed.
- **The log** records outcomes as codes ([ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md), [ADR 0043](0043-keep-a-bounded-record-of-the-log-for-support.md)), nothing about the person.
- **Before 1.2 is submitted,** the privacy policy's "What the app sends" says, along these lines: "The app downloads updates of its trade CVs, the same public files for everyone, from Apple, which also delivers the app. PrestoCV receives nothing about who downloads them, and the app sends nothing about you. Apple handles these downloads under its own privacy policy." Its promise to ask before sending data covers data about the person; the notes for App Review say the same. The privacy manifest gains no tracking domain and no required-reason API: the store keeps its own times, uses no `UserDefaults`, and reads files with a byte cap, not a size query (reason C617.1, already declared, would cover one).

### 10. Targets and edges

- **The ports** of `TradeCVsUpdates` ([R3](../rules.md#r3-ports-belong-to-the-consumer-adapters-live-in-their-own-targets)): a source of packs (version and size, download, a file read within a byte limit, removal); a P-256 check and SHA-256; the store; the floor; the baseline (the bundled manifest, forms and norm lists); the build number; a clock. Each is `Sendable`, `async` where it touches the network or the disk, and lets a `CancellationError` through.
- **The app.** The composition root alone makes the source of packs, the store and the floor (R4) and implements the coach's port with the merged set. `PrestoCVWorkflowPorts` gains `TradeFormsRefreshing`, called at the coach's start, which logs and never throws. On iOS, `App/` runs the task (`backgroundTask(.appRefresh(_:))`) and `Platform/` schedules it (`BGTaskScheduler`); the `Info.plist` gains the task's identifier, the `fetch` mode and the Background Assets keys. File protection, backup exclusion and the keychain stay in their adapters ([R11](../rules.md#r11-platform-code-lives-only-in-adapters)).
- **The rows for `modules.md`,** each added by the code pull request that adds its target or edge:

  | Target | Change | Role | Platforms | May import |
  |---|---|---|---|---|
  | `TradeCVsUpdates` | new, package `TradeCVs` | domain: manifests, root messages, trust, choice and checks of forms, refresh, merged set | iOS, macOS, Linux, Android | `TradeCVs`, `TradeCoach`, Foundation |
  | `TradeCVsUpdatesFiles` | new, package `TradeCVs` | adapter: the store | iOS, macOS, Linux | `TradeCVsUpdates`, Foundation, Synchronization |
  | `TradeCVsUpdatesKeychain` | new, package `TradeCVs` | adapter: the floor | iOS, macOS | `TradeCVsUpdates`, Foundation, Security |
  | `TradeCVsUpdatesAssetPacks` | new, package `TradeCVs` | adapter: the pack, the path, CryptoKit | iOS, macOS | `TradeCVsUpdates`, Foundation, BackgroundAssets, CryptoKit, Network, Synchronization |
  | `TradeCVsBundled` | adds an edge | adapter: the baseline | unchanged | adds `TradeCVsUpdates` |
  | `PrestoCVWorkflowPorts` | adds a port | app ports | unchanged | unchanged |
  | `PrestoCVComposition` | adds edges | composition root | unchanged | adds the five targets above |
  | `Platform/` | adds a framework | platform shims | unchanged | adds BackgroundTasks |
  | `TradeCVsDownloader` | new app extension | the system's pack downloads | iOS, macOS | StoreKit, BackgroundAssets |
  | `TradeCVSigner` | new, `Tools/TradeCVSigner`, outside the release workflows | the signing app | iOS | SwiftUI, CryptoKit, LocalAuthentication, Foundation, `TradeCVs`, `TradeCVsUpdates` |
  | `TradeCVPublishing` | new, `Tools/TradeCVTool` | tool library: manifest, signing file, pack, root messages | tool | Foundation, `TradeCVs`, `TradeCoach`, `TradeCVsUpdates` |
  | `TradeCVEdge` | adds a package | tool edge: signatures, hashing, `ba-package` | tool | adds `Crypto` |

### 11. Out of scope

The question words online (localised packs are not used); anything per person; the own host and the server (#132); the norm lists online; the skill packs (#230), the open-data copy and the designs, each free to reuse this format; a screen about updates; a background refresh on macOS.

## Consequences

- **Easier.** A corrected trade CV, or a new trade within the app's tokens and norms, reaches people once App Review approves the pack; the bundle still works alone; no new party sees the person; a lost or misused key needs a root message, not a release; one wrong form stops only its trade.
- **Harder.** Each publish waits for App Review (a day or two, not measured) and reaches only iOS and macOS. The app gains an extension, an app group, a keychain item and its first downloads. A publish takes two pull requests, a signature on the phone and a yes per submission; the owner keeps the phone and the paper key, builds the signing app in the clean account, and recovers offline. A new signing key means reading every form whole again on the phone, over one publish or several. A new token or norm still needs a release. The security areas gain the new code, this ADR and its runbook.
- **Cost** ([vision](../../product/vision.md), principle 7): one pack of about 0.6 MB, hosted with the membership the app already pays.
- **Tests.** Each rule has a test in the pull request that builds it, each row of section 3's table and its failure included. The less obvious ones:
  - manifests and root messages signed with swift-crypto, and a root message signed by the runbook's OpenSSL steps, verify with the CryptoKit adapter (test keys, never kept, ADR 0041); a DER signature that is not strict is refused;
  - a manifest and a `stop` at every maximum fit their limits;
  - the fault kinds that refuse a form are pinned against `Fault.Kind`;
  - the signing app refuses a form off its hash, a missing form, a wrong version or `previous`, and shows every form whole for a new key; on the owner's phone, before the first publish, a reinstall with a renewed profile keeps the key.
- **Follow-ups:** each change named above lands in the code pull request that needs it, with R8 (the pack as untrusted input, entering only through the refresh), `modules.md`, `rules.json` and the security areas.
- **Open technical checks,** settled in the code pull requests, none a question for the owner: that `checkForUpdates()` and `assetPack(withID:)` give the live `version` with no download and `ensureLocalAvailability(of:)` fetches a removed pack again, within a background task (failing one id, an id per publish, its candidates tried in rotation so that bogus higher ids cannot hold every refresh); how a cancelled download resumes; whether archiving frees one of the 200 packs, and which characters an id allows; App Review's time for a pack alone, and whether both platforms are one review; whether the system's downloads honour Low Data Mode; that macOS behaves the same, never downloading at installation; that Apple's Linux packaging tools build the same pack as Xcode's; whether the project's App Store Connect key may create, upload and submit packs; how a scheduled check reads the live pack without a secret (the macOS app's App Store build on a project machine, or a read-only API key, itself a secret, ADR 0041).
- **Left for the owner:** accepting this ADR after its review.

## Alternatives considered

| Alternative | Why not |
|---|---|
| An own host now (GitHub Pages, Cloudflare, the server of #132) | No review wait and Android, but GitHub logs each downloader's IP address, and a host is one more service; the later route (D1). |
| An `essential` or `prefetch` pack, or a first request at the first launch | People who never open the coach would download too. |
| "Check for updates", then "Install" (one review's choice) | Most people never tap it, so corrections would not reach them. |
| No signature, trusting the channel | The App Store Connect account would decide what the coach proposes. |
| Ed25519, or ML-DSA | The Secure Enclave does not hold Ed25519; ML-DSA is new in both libraries, with 3.3 KB signatures, and a later format can move to it. |
| A signing key that may change the keys, or key changes only in releases | A misused key could lock the owner out; app versions that miss a release would stop updating. |
| A 90-day expiry (one review's choice), or an end of downloads per release | They fail phones that cannot refresh; root messages already cover a misused key. |
| The Update Framework, whole | Online timestamp keys, no maintained Swift client; its hashes, snapshot, floor, root rotation and limits are taken. |
| Checks at publish only, or norm lists in the pack | A misused key's form would reach the coach less checked, or bring its own norms. |
