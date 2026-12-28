# 0046. Update the trade CVs between releases

- **Status:** Superseded by [0048](0048-update-the-phrase-bank-from-our-own-site.md) (2026-12-27)
- **Date:** 2026-12-20
- **Related:** issue #868 (this decision, in 1.2), #866 and #867 (the baseline), #230 (the skill packs), #507 (the trade CVs), #718 and #719 (the coach), #132 (the server); [ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md) (completed by this one), [ADR 0041](0041-keep-secrets-out-of-the-repository.md), [ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md), [ADR 0043](0043-keep-a-bounded-record-of-the-log-for-support.md), [ADR 0039](0039-keep-long-work-off-the-main-actor.md), [ADR 0045](0045-give-every-entry-of-a-cv-an-id-and-store-it-in-schema-2.md), [ADR 0024](0024-run-apple-ci-and-releases-on-xcode-cloud.md), [ADR 0029](0029-check-pull-requests-on-the-mac-mini.md), [ADR 0026](0026-keep-the-core-portable-to-android.md), [ADR 0002](0002-cvpdfexporter-standalone-and-portable.md); [R3](../rules.md#r3-ports-belong-to-the-consumer-adapters-live-in-their-own-targets), [R4](../rules.md#r4-one-composition-root), [R7](../rules.md#r7-errors-are-typed-per-context-and-translated-at-the-boundary), [R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary), [R11](../rules.md#r11-platform-code-lives-only-in-adapters), [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema), [R13](../rules.md#r13-localisation-happens-at-the-edges), [R17](../rules.md#r17-dependencies-come-in-through-the-initialiser), [R18](../rules.md#r18-pure-targets-stay-portable-to-android), [R19](../rules.md#r19-long-work-never-runs-on-the-main-actor)

## Context

- **The trade CVs ship inside the app:** 20 trades in 7 markets in 1.2 ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md)). #866 (#867, in review) bundles them in `TradeCVsBundled` with `approved.json`, the SHA-256 of each form the owner approved, and tests that refuse a form not on it or a token with no words in an app language. A correction waits for a release; the owner decided (#868) that approved trade CVs reach the app without one.
- **The app makes no network request of its own today,** as its privacy texts say ([store listing](../../release/store-listing.md)).
- **Apple-hosted asset packs** (read on 2026-12-20: [Downloading](https://developer.apple.com/documentation/backgroundassets/downloading-apple-hosted-asset-packs), [Overview](https://developer.apple.com/help/app-store-connect/manage-asset-packs/overview-of-apple-hosted-asset-packs/), [Submit](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-apple-hosted-asset-packs/), [Size limits](https://developer.apple.com/help/app-store-connect/reference/app-uploads/apple-hosted-asset-pack-size-limits/), [Uploading](https://developer.apple.com/documentation/appstoreconnectapi/managing-apple-hosted-background-assets)):
  - for apps on TestFlight and the App Store that target iOS 26 and macOS 26 or later; free with the membership, 200 packs per app record; archiving a pack removes all its versions;
  - each upload of a pack id is a new version, which passes App Review before external TestFlight or the App Store and then replaces the earlier one for every user; uploading needs the role Account Holder, Admin, App Manager or Developer, submitting one of the first three;
- **Where agents work:** the owner's desktop and the Mac mini ([ADR 0029](0029-check-pull-requests-on-the-mac-mini.md)); they upload TestFlight builds with the project's App Store Connect key, of role App Manager. None runs on the owner's iPhone or in a macOS account of the owner's MacBook that agents never use.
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
- **One id, a new version per publish:** `trade-cvs-f<format>-r<generation>`, such as `trade-cvs-f1-r1`, for the manifest's format and the recovery key's generation (section 3). Not an id per publish: with weekly publishes the 200 packs last four years if archiving frees none, and bogus higher ids could crowd the candidates. The app trusts the signed manifest inside, never the id or Apple's version.
- **Taking it:** `checkForUpdates()` and `assetPack(withID:)`; nothing more when the `version` is the one taken last or `downloadSize` is over its limit; else `ensureLocalAvailability(of:)`. Each file is read by a path built from validated parts, at most its limit plus one byte, so a larger one is refused unparsed; what passes is copied into the app's store (section 6), and the pack is removed.
- **The project adds** a downloader extension from Apple's template with no code of ours (no `shouldDownload(_:)`), App Groups on the app and the extension, and the `Info.plist` keys `BAAppGroupID`, `BAHasManagedAssetPacks` and `BAUsesAppleHosting`.
- **A format an older app cannot read** is a new format, in a pack of its own id; within a format the reading is strict.
- **Retiring a pack.** Archiving removes every version, a final `stop` too (verified, Context), so a pack whose last message is a `stop` stays live at least 24 months, or as long as Apple hosts it if less (an open check), before it is archived; the residual risk is a device offline longer, which keeps its last state.

### 2. The manifest and its signature

- **The envelope:**

  ```json
  { "payload": "{\"format\":1,\"epoch\":1,\"version\":12, … }", "key": "<key id>", "signature": "<base64 of 64 bytes>" }
  ```

  The payload is the manifest's JSON as a string; its signature is checked over its exact bytes before parsing, so no canonical JSON is needed and the parser never reads unsigned text.
- **The signed bytes** are `PrestoCV trade CVs v1`, a line feed and the payload's UTF-8 bytes (`PrestoCV trade CVs root v1` for a root message). The **fingerprint**, the manifest's identity, is their SHA-256 in lowercase hexadecimal, shown to a person in groups of four.
- **The payload:**

  ```json
  {
    "format": 1, "epoch": 1, "version": 12,
    "previous": "<the fingerprint of version 11>",
    "source": "<the commit of main it was rebuilt from>",
    "forms": [{ "market": "it-IT", "trade": "cook", "revision": 3, "schema": 2,
                "sha256": "<64 lowercase hex>", "bytes": 32423 }]
  }
  ```

  - `version` counts the epoch's manifests from 1; `previous` is the fingerprint of the epoch's previous manifest, and JSON `null` for version 1: each signing key starts its own chain (section 3).
  - `forms` lists the forms of `approved.json` (section 8), a market and trade's entries newest first, so that an older app version can take an older revision. `revision` grows with each approved change of the trade's form in that market.
  - No entry field can change for the same hash: a revision never names other bytes nor a hash another revision, and the form holds its market, trade, schema and `minimumBuild` (the lowest app build that may use it, added to schema 2 before 1.2), which its hash and the signing screen's diff cover.
  - Nothing in the payload names a signing key.
- **ECDSA on P-256 with SHA-256,** which the Secure Enclave keeps and CryptoKit and swift-crypto verify, as raw 64 bytes (r, s). A key's **fingerprint** is the SHA-256 of its 65-byte X9.63 public key, the 64 hexadecimal digits a person compares; its id, their first 16, only labels an envelope. The random number of a signature comes from the Secure Enclave or OpenSSL, never our code; a signature can be altered into another valid one, so none serves as an identity.
- **Limits,** pinned by a test and checked before parsing by the device, the bundle's test, the signing app and the tool, each above the most the rules allow: a form 128 KiB, exactly its `bytes`; a manifest 320 KiB, for 1,000 entries whose forms total at most 32 MiB (252 KiB at their longest); a root message 96 KiB, for a `stop` of 1,000 hashes (68 KiB); a generation's chain 8 MiB, over a hundred such `stop`s; a pack 48 MiB (40.3 MiB at most); the store 96 MiB (two sets of forms during a switch and two state files, 81 MiB at most).

### 3. Trust

- **The app pins** ([R4](../rules.md#r4-one-composition-root), [R17](../rules.md#r17-dependencies-come-in-through-the-initialiser)), none of it secret: the recovery public key and its generation, its release's epoch, and that epoch's signing public key. A release is cut only when its newest root message is a `key` and its bundled manifest is of that epoch, which its check verifies.
- **The signing key** (D3) is made by the signing app (section 8) in the Secure Enclave of the owner's iPhone alone, with `privateKeyUsage` and `biometryCurrentSet`: only the face enrolled when it was made can sign, not a passcode seen over the owner's shoulder (which `userPresence` would allow); a new Face ID enrolment ends the key (row 5).
- **Root messages,** in an envelope like a manifest's, signed by the recovery key (D4, section 8):

  ```json
  { "format": 1, "epoch": 2, "action": "key", "key": { "id": "<key id>", "publicKey": "<base64 of 65 bytes>" } }
  { "format": 1, "epoch": 3, "action": "stop", "approved": ["<64 lowercase hex>"] }
  ```

  One chain per generation, which the pack holds whole: `root/1.json` is the first signing key's `key`, and each later message raises the epoch by exactly one, so an exposed recovery key cannot move a device to the highest epoch at once. Every change of signing key is a `key`, naming a key no earlier message named. A `stop` names the forms that stay approved, the hashes of `approved.json`, as `trade-cv root prepare` writes it. A chain is bounded by size, not count: `root prepare` refuses a `key` that would leave no room for a full `stop`.
- **A device's trust state:** its generation; the root messages above its release's epoch, which give its epoch (the higher of theirs and its release's) and its key; the manifest it accepted; and its **floor**, the highest (epoch, version) it accepted, epoch first, with version 0 for an epoch with no manifest, never below the bundle's, and the fingerprint of the manifest at it (none at version 0).
- **One rule: a device uses the forms its current list names, nothing else.** The **current list** is the newest, by (epoch, version), of the bundled manifest, the accepted one and the last `stop` (version 0 of its epoch), which keeps the bundled manifest's entries whose hashes it names. A form is withdrawn by being left out, with no withdrawal list; the floor alone prevents going back. The safe failure is a hidden trade, never a form no current signature names.
- **States and events.** This table holds every rule on epochs, versions and keys.

  | State or event | The device | The signing app | Limits; failure |
  |---|---|---|---|
  | **1. Bootstrap:** a fresh install; the first manifest ever | Its pins; the bundled manifest, read strictly (section 4), as its current list; the bundle's floor. | Signs with a key only after importing the `key` naming it, checked with its pinned recovery key; that key's first manifest: version 1, `previous` `null`, against an empty set. | A failing bundle is not released (section 4). |
  | **2. Publish** | A manifest of its epoch, by its key, above its floor, or at it only with the floor's fingerprint, which becomes its current list. | Its key's epoch, its last `version` plus one, its last fingerprint as `previous`. | Section 2's limits. A failing manifest is refused whole; a failing form alone is skipped (section 5). |
  | **3. Planned key change:** a `key`, one epoch up | The `key` with the pack's manifest of that epoch, at any version, in one switch. | A new key, as in row 1. | Without a passing manifest, nothing changes until a pack brings both. |
  | **4. `stop`, and the restart** | A `stop` at once, alone: nothing downloaded is used, only the bundled forms it names. No manifest until a `key` one epoch up, as in row 3. | Nothing more from the stopped key; the restart is a new key. | At most 1,000 hashes; the pack holds no manifest until the `key`. |
  | **5. A phone lost, stolen, reset or replaced, a changed Face ID; a suspected misuse** (a mistaken signature, a tampered signing app, coercion) | Row 3, after a `stop` when misuse is suspected. | No trusted baseline: the last manifest may be the misused one, and any copy reaching the new phone passed where agents run. The new key starts empty, so its first manifest, which lists every trade (one left out is hidden), is read whole, over several sittings if needed. | The owner checks the new key's fingerprint before signing its `key` (section 8). |
  | **6. Catch-up:** missed publishes or epochs | The root messages above its epoch, in order, each verified and one epoch up; each `stop` at once; the `key`s after the last `stop` only with the pack's manifest of the last `key`'s epoch, at any version. The newest manifest replaces any missed. | — | The chain ends at the first failing or missing message, or where it would pass 8 MiB: the `stop`s before it apply, the `key`s wait. |
  | **7. A stored state lost, corrupted or unreadable** | The newest state file that verifies and is not below the keychain's floor (section 6), never an older copy. With none: the bundle, as in row 1, when there is no floor or its manifest is not below it; else no trade CV until a refresh reads the pack again and rebuilds the current list from it and the bundle, not below that floor. At the floor, only the manifest of the keychain's fingerprint passes. | — | A typed error; the refresh comes at the coach's next start or background task. |
  | **8. A release with a new recovery key** (the paper one lost or exposed, or its chain full) | A new generation and pack id: the old state and keychain item are dropped, and the device starts as in row 1. | Rebuilt with the new recovery key; its key is named by the new chain's `root/1.json`. | Older app versions keep the old pack; one whose recovery key was exposed gets a last `stop`, then is retired (section 1). |

- **The checks, in order** ([R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary)): the pack's size; each root message, within the chain's 8 MiB: its size, envelope, recovery signature and payload (`format` 1, `epoch` the next, a `key`'s 65-byte public key on the curve and matching its id, a `stop`'s hashes, at most 1,000, none twice); the manifest's size, envelope (key id `^[0-9a-f]{16}$`, a 64-byte signature) and signature by the epoch's key; then its payload: `format` 1; `epoch` and `version` as the table says; `version`, `revision`, `schema` whole numbers from 1 to 2⁵³−1; `market` `^[a-z]{2}-[A-Z]{2}$`; `trade` `^[a-z0-9-]{1,64}$`; each hash `^[0-9a-f]{64}$`, `previous` `null` exactly when `version` is 1; `source` `^[0-9a-f]{40}$`; sizes from 1 to the form limit; at most 1,000 entries, 32 MiB together; no hash twice; a market and trade's entries in falling revision order. An unknown key, or a key twice in one object, is refused. A payload that breaks a rule is refused whole; an entry of a market or schema this version does not know, matching the patterns, is skipped.
- **No expiry** (Alternatives). A freeze, by whoever controls the channel publishing nothing, is accepted: the app keeps approved content and each release brings newer forms.
- **A misused signing key** can, until a root message arrives and only through a pack App Review approved, publish forms that pass every check but say something false in plain words, leave forms out, hiding their trades, and publish a huge version. A `stop` undoes all three, and no session fills from a form it drops (section 7); every line the coach fills stays a proposal the person confirms.

### 4. Which form an app version uses

- **An entry is usable** when this version reads its schema, its build is at least the form's `minimumBuild` (for what tokens cannot say, such as a needed fix of the filler), it knows every token of the form, and the form passes section 5 and was not set aside.
- **Tokens.** `TokenKinds` in `TradeCoach`, which lists the flags and slots the app asks, gains the roles and employer types, so the token-key check covers a vocabulary closed in code. A token keeps its meaning for ever.
- **The bundle carries a signed manifest,** beside its forms named by hash, and uses only the forms it names; it replaces #866's list of hashes in the app. Tests and the release check verify its signature; the device reads it with the same strict reader without checking it again, since it comes inside the app Apple signed.
- **Per market and trade,** the app takes the first usable entry of its current list, newest first, and hides the trade when none is left: an app version too old for every listed revision, or on which each fails, loses it until a list names one it can use.
- **A form whose hash equals a bundled one is read from the bundle.**
- **The coach reads forms through its own port** (#718), which the composition root implements with the current list. A downloaded form on which the coach or the filler fails is reported through it, logged with a typed code and set aside by hash; its trade takes the next usable entry.

### 5. Refresh and the checks on the device

- **Nothing before the coach is used,** so people who never open it download nothing (no `essential` or `prefetch` pack); its first start starts the first refresh. Then **automatically, about once a day,** with no question and no notice: through a `BGAppRefreshTask` on iOS, asked for 24 hours after each check; and at a start of the coach when the last success is over a day old and no attempt was made in the last hour, without making the coach wait.
- **Every market, whole** (D7). **Low Data Mode is respected:** no download on a constrained path (Network framework); cellular is allowed. **Bounded:** 25 seconds in the background task, cancelled when it expires; off the main actor ([R19](../rules.md#r19-long-work-never-runs-on-the-main-actor)); one refresh at a time.
- **Every form is checked before use:** its size and SHA-256; a strict reading by `TradeCV.decoded(from:)`, with its entry's trade, market and schema and a `minimumBuild` from 1 to 2⁵³−1; every token known; and `faults(of:norms:)` with the norm lists the app bundles, every fault refusing it but the warning `onlyGendered`, so a form naming a norm this release's list lacks (`normNotOnList`) waits for the release that bundles it.
- **The text rule,** a new fault kind in `Check.swift`, so that the tool, the bundle's test, the signing app and the device refuse the same forms. It reads the texts a form writes itself: the trade's names and aliases, and the wordings of summary sentences, roles and skills (norm names and titles must equal the bundled list's). No check catches a false claim in plain words: that is the owner's review (section 8).
  - Unicode NFC: a text NFC would change is refused, never normalised (standard library only, [R18](../rules.md#r18-pure-targets-stay-portable-to-android)).
  - Only letters of the market's scripts (a closed list per market in code: Latin for today's seven), digits, the space, French typography's no-break spaces and a closed list of the markets' punctuation in code: no control, format (bidirectional, zero-width), private-use or unassigned character, no `<`, `>`, `\` or backtick.
  - No address: no `@`, `://` or `www.`, and no dot between two letters or digits, with every slot replaced by a letter and again by a digit, which catches `jobs-example.com`, `jobs2.com` and `jobs{years}.com`.
  - A wording has at most 300 characters, a trade's name 48 (`ShortName.longest`).
- **A line's `source`,** never shown, matches its origin's pattern: `http://data.europa.eu/esco/(occupation|skill)/` and a UUID for ESCO; `https://www.onetonline.org/link/summary/` and `\d{2}-\d{4}\.\d{2}` for O*NET; `[A-N]\d{4}` for ROME; `[a-z][a-z0-9-]{0,31}` for `model` and `written`.
- **The outcome is per form,** as each form is signed alone: a failing form is skipped, logged with a typed outcome naming its market, trade and check, and set aside if it matches its hash; a missing file, or bytes off their hash, is taken again from the next pack. Its trade takes the next usable entry.
- **Atomic switch:** after removing forms the current list does not name, every listed form this version can use is copied, named by hash; then the state, by atomic rename, and the keychain item (section 6); then the forms the new list no longer names are removed, so the store holds at most two sets. A failed refresh keeps what the app had; each outcome is a typed code ([R7](../rules.md#r7-errors-are-typed-per-context-and-translated-at-the-boundary)), and a `CancellationError` passes through unchanged.

### 6. Where the downloaded set is stored

- **`TradeCVs/` under Application Support,** away from the CVs, the support record and the app group, its path from the composition root; not `Caches`, which the system may empty. Excluded from backup; protected until the first unlock (`completeUntilFirstUserAuthentication`) so that a background refresh can write.
- **It holds** the forms, named by hash, and a state, versioned and read strictly ([R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema)): the root messages, the envelope of the accepted manifest, the hashes set aside, Apple's version taken last, and the times of the last check and success, from the injected clock. Epoch, key, floor and current list are derived from the signed messages, never stored bare in it; at each load every envelope is verified again, and each form is hashed when read.
- **The floor, apart from the files:** a keychain item, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, never synchronised, holds the generation and the floor with its fingerprint. It is written after each state, and raised by a load that finds a newer state that verifies; row 7 of section 3's table says how a load uses it.
- **The app's sandbox is the boundary:** whoever can write the container can change the app, so these checks catch corruption, not an attacker. The state is written in turn to two files, each by atomic rename.
- **Erasing the person's data leaves the folder and the item alone:** nothing in them is theirs.

### 7. A CV the person already made never changes

- **A refresh has no port to the CVs.** A CV keeps each line's text ([ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md)); only a new coach session reads the current form.
- **The CV records its form's hash** (an optional field of schema 2, [ADR 0045](0045-give-every-entry-of-a-cv-an-id-and-store-it-in-schema-2.md)); when the current list no longer names it, the CV's screen may show a neutral note, "a newer text of this trade exists", never while the trust state is being rebuilt (section 3, row 7).
- **An unfinished session resumes with the current form.** When its hash changed, an answer whose question, choices or conditions changed, or whose choice the form words differently (a role's name, which `CoachResult` reads from the form), is asked again with the earlier answer proposed, never resolved silently.
- **Before filling, the session's form must still be on the current list;** otherwise the session ends with a note, keeping the person's answers for when the trade has a usable form again.

### 8. Publishing and signing

- **`approved.json` on `main` is the only source** (#866) of what a manifest lists. It gains each form's revision, keeps an older revision while app versions in use bundle it or cannot use the newer one, so that a `stop` still names it, and loses a form to withdraw it. A correction of wrong content, or of a `minimumBuild` too low, drops the older revisions, which would also serve new apps whose newest entry fails; older apps lose that trade until they update. A release bundles the approved set at its commit with its signed manifest; forms are named by hash, so a new one lands beside the one it replaces.
- **A publish:**
  1. **The content pull request** adds, changes or removes forms on `approved.json`; `trade-cv manifest --check` prints the change. The owner reads each changed form's expert panel and filled examples; the owner's yes is the merge (D2).
  2. **The rebuild.** `trade-cv manifest build` writes from the merged commit the payload (`version` and `previous` as section 3's table says, keys in a fixed order, no spaces) and the **signing file**: the payload with every listed form the epoch's key has not signed, every one for a new key. Its fingerprint is posted on the pull request; the file goes to the phone by AirDrop.
  3. **The signature.** The signing app reads the file strictly, hashes every form against its entry, finds every listed form in the file or its last signed set, and runs the text rule on each, so that what it shows is what the bytes say. It accepts only what rows 1 and 2 of section 3's table allow, and no hash whose revision changed. Its screen shows, against its last signed set, every change to the entries (a revision added, dropped or reordered, any field); each new form as a diff of every field (names, aliases, wordings, slots, conditions, norms, `minimumBuild`) from the newest signed form of its market and trade; a new trade's form, and every form for a new key, whole. The owner reads it, checks the fingerprint against the pull request's, and signs with Face ID; the signature returns by AirDrop.
  4. **The signature pull request.** `trade-cv manifest attach` builds the envelope, refusing a signature the epoch's key does not verify or a payload that is not the rebuild of its `source` (the pull request's checks repeat both), and commits it, removing the bundled forms it no longer names.
  5. **The pack.** `trade-cv pack` lays it out from `main`, checks it with the device's rules and runs `ba-package`; it is uploaded with the project's key ([ADR 0041](0041-keep-secrets-out-of-the-repository.md)), tried on internal TestFlight, and submitted with the owner's yes (D6).
- **The signature is the content authority.** Agents and CI run `manifest`, `attach`, `pack` and `verify`, which need no key. The agents' key (App Manager) can submit, but a pack the owner did not sign changes nothing on a phone: the yes per submission is a process rule, and a Developer-role key, which cannot submit, a later hardening.
- **The signing app,** `Tools/TradeCVSigner`, an iOS app with its own Xcode project and bundle id:
  - pins the recovery public key and generation; holds one key at a time, made when the owner asks, deleting the old; shows its fingerprint in groups of four;
  - signs as step 3 says, each signature with a fresh `LAContext`, so one Face ID signs one payload, and keeps what it signed as its last set;
  - imports only what section 10 lists, with no network request, outside package or build script, which source checks hold.
- **Nothing trusted is built where agents run.** The owner builds the signing app in the MacBook account agents never use, from a fresh clone at a reviewed commit checked against the merged pull request, and installs it with Xcode and development signing, never through TestFlight; its code gets the full review, the final gate included.
- **Its lifecycle.** The key's wrapped representation (`dataRepresentation`, usable only by this phone's Secure Enclave) stays in the keychain, `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly`. Before the yearly development profile ends, the owner reinstalls the app over itself, same team and bundle id, keeping the item. Deleting the app (iOS does not promise to keep its keychain items), a new team, bundle id or phone, removing the passcode or a new Face ID enrolment loses the key (row 5), as the app's first screen says.
- **The recovery key (D4) uses standard tools,** never a binary of ours, which, built where agents run, could print a predictable key: OpenSSL 3 on a live Linux image checked against its signed checksums, started with no network, its files in memory. The commands are in the [recovery key runbook](../../maintainers/phrase-bank-recovery-key.md); the rules:
  - the paper, in two places and never typed into a networked machine, holds the private key's 32 bytes and the public key's fingerprint; a key rebuilt from it is used only when its fingerprint matches the paper and the pin;
  - the owner reads each payload of `trade-cv root prepare` offline before signing; for a `key`, all 64 digits of its key's fingerprint, computed by OpenSSL, must equal the signing app's;
  - `trade-cv root attach` converts the DER signature to raw (r, s), refusing a DER that is not strict (one sequence of two minimal positive integers, nothing after), verifies it with the pinned recovery key and makes the envelope.
- **The monitor.** `trade-cv verify <pack folder>` reads a pack with the device's rules; the owner runs it before each submission, until a scheduled check without a secret exists.
- **The tool verifies and hashes with swift-crypto** (`Crypto`, Apple's package with CryptoKit's API, pinned), since Foundation on Linux has neither; the app gains no dependency. It encodes with the types of `TradeCVsUpdates` that the app and the signing app decode, where the approved list's reader moves.

### 9. Privacy

- **The project receives nothing, and the app sends nothing about the person:** no server of ours is in the path, no log, no count, so "Data Not Collected" stays true with no consent step (D5; Apple's [guidance](https://developer.apple.com/app-store/app-privacy-details/) leaves data Apple collects outside the developer's answers). The app asks the system for its pack, the same for every device, with no query, cookie, account or identifier of ours, whatever the person's trade, answers or markets. Apple handles the download under its own privacy policy and may see the device's IP address and Apple Account, as for the app's updates.
- **No device authentication** (D5): App Attest would send a key id that identifies the installation and needs a server; the files are public and signed.
- **The log** records outcomes as codes ([ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md), [ADR 0043](0043-keep-a-bounded-record-of-the-log-for-support.md)), nothing about the person.
- **Before 1.2 is submitted,** the privacy policy's "What the app sends" says, along these lines: "The app downloads updates of its trade CVs, the same public files for everyone, from Apple, which also delivers the app. PrestoCV receives nothing about who downloads them, and the app sends nothing about you. Apple handles these downloads under its own privacy policy." Its promise to ask before sending data covers data about the person; the notes for App Review say the same. The privacy manifest gains no tracking domain and no required-reason API: the store keeps its own times, uses no `UserDefaults`, and reads files with a byte cap, not a size query.

### 10. Targets and edges

- **The ports** of `TradeCVsUpdates` ([R3](../rules.md#r3-ports-belong-to-the-consumer-adapters-live-in-their-own-targets)): a source of packs (version and size, download, a file read within a byte limit, removal); a P-256 check and SHA-256; the store; the floor; the baseline (the bundled manifest, forms and norm lists); the build number; a clock. Each is `Sendable`, `async` where it touches the network or the disk, and lets a `CancellationError` through.
- **The app.** The composition root alone makes the source of packs, the store and the floor (R4). `PrestoCVWorkflowPorts` gains `TradeFormsRefreshing`, called at the coach's start, which logs and never throws. On iOS, `App/` runs the task (`backgroundTask(.appRefresh(_:))`) and `Platform/` schedules it (`BGTaskScheduler`); the `Info.plist` gains the task's identifier and the `fetch` mode. File protection, backup exclusion and the keychain stay in their adapters ([R11](../rules.md#r11-platform-code-lives-only-in-adapters)).
- **The rows for `modules.md`,** each added by the code pull request that adds its target or edge:

  | Target | Change | Role | Platforms | May import |
  |---|---|---|---|---|
  | `TradeCVsUpdates` | new, package `TradeCVs` | domain: manifests, root messages, trust, choice and checks of forms, refresh, current list | iOS, macOS, Linux, Android | `TradeCVs`, `TradeCoach`, Foundation |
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

The question words online (localised packs are not used); anything per person; the own host (the same files and trust rules behind a second adapter of the same port) and the server (#132); the norm lists online (a misused key could bring its own norms); the skill packs (#230), the open-data copy and the designs, each free to reuse this format; a screen about updates; a background refresh on macOS.

## Consequences

- **Easier.** A corrected or new trade CV within the app's tokens and norms reaches people once App Review approves the pack; no new party sees the person; a lost or misused key needs a root message, not a release; one wrong form stops only its trade.
- **Harder.** Each publish waits for App Review (a day or two, not measured), reaches only iOS and macOS, and takes two pull requests, a phone signature and a yes per submission; the owner keeps the phone and the paper key and reads a new key's first manifest whole. The app gains an extension, an app group, a keychain item and its first downloads. Failing safe hides a trade: where no listed revision suits an app version, under a `stop` not naming its bundled form, and after a lost state with the bundle below the floor, until a refresh. A new token or norm still needs a release.
- **Cost** ([vision](../../product/vision.md), principle 7): one pack of about 0.6 MB (measured on 2026-12-20), hosted with the membership the app already pays.
- **Tests.** Each rule has a test in the pull request that builds it, each row of section 3's table and its failure included. Named tests, the reviews' counterexamples among them:
  - swift-crypto's signatures, and a root message signed by the runbook's OpenSSL steps, verify with the CryptoKit adapter (test keys, never kept, ADR 0041); a DER that is not strict is refused;
  - a manifest and a `stop` at every maximum fit their limits; the fault kinds that refuse a form are pinned against `Fault.Kind`;
  - the signing app refuses a form off its hash, a missing form, a wrong version or `previous`, and shows a changed trade name in its diff and every form whole for a new key; on the owner's phone, before the first publish, a reinstall with a renewed profile keeps the key;
  - both state files lost: at the floor, only the keychain's fingerprint passes;
  - an offline reinstall uses a bundle at or above the keychain's floor, and hides every trade with one below it;
  - a raised `minimumBuild` is a new hash: a session on the old form ends before filling, and no later `stop` names it;
  - the signing screen shows a revision added, dropped or reordered; it refuses a hash whose revision changed;
  - with the pack gone, a device keeps its state; losing it with the bundle below the floor hides every trade;
  - once a correction drops the older revisions, a failing newest entry hides the trade;
  - no CV shows the note while the trust state is being rebuilt;
  - a first manifest, ever or of a new key, at version 1 with `previous` `null`, is signed and accepted;
  - a corrupted newest state file brings back no older copy;
  - a form the accepted manifest dropped stays unused after lost state, even if an older bundle names it;
  - a failing newest entry never falls back to an unlisted earlier download;
  - catch-up over missed publishes and epochs, an epoch's first manifest among them, from the one pack;
  - a root message more than one epoch up is refused;
  - `root prepare` keeps room for a full `stop`; past 8 MiB, the `stop`s apply and the `key`s wait;
  - a `stop` or `key` during a session ends it before filling, keeping the answers.
- **Follow-ups,** in the code pull requests that need them: R8 (the pack as untrusted input, entering only through the refresh), `modules.md`, `rules.json` and the security areas.
- **Open technical checks,** for the code pull requests, none a question for the owner: that `checkForUpdates()` and `assetPack(withID:)` give the live `version` without a download and `ensureLocalAvailability(of:)` fetches a removed pack again, in a background task (else an id per publish, tried in rotation); resuming a cancelled download; whether archiving frees a pack, how long Apple hosts one, and an id's characters; review time, and one review for both platforms; Low Data Mode; no download at installation on macOS; Linux packaging equal to Xcode's; the project key's rights on packs; how a scheduled check reads the live pack without a secret.

## Alternatives considered

| Alternative | Why not |
|---|---|
| An own host now (GitHub Pages, Cloudflare, #132's server) | Faster and on Android, but GitHub logs downloaders' IP addresses and a host is one more service; the later route (D1). |
| "Check for updates", then "Install" | Most people never tap it, so corrections would not reach them. |
| No signature, trusting the channel | The App Store Connect account would decide what the coach proposes. |
| Ed25519, or ML-DSA | The Secure Enclave lacks Ed25519; ML-DSA is new in both libraries, with 3.3 KB signatures; a later format can move to it. |
| A signing key that may change the keys, or key changes only in releases | A misused key could lock the owner out; app versions that miss a release would stop updating. |
| A 90-day expiry, or an end of downloads per release | They fail phones that cannot refresh; root messages already cover a misused key. |
| The Update Framework, whole | Online timestamp keys, no maintained Swift client; its hashes, snapshot, floor, root rotation and limits are taken. |
