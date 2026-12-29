# 0048. Update the phrase bank from our own site

- **Status:** Accepted (by the owner, 2026-12-27)
- **Date:** 2026-12-27
- **Related:** [ADR 0046](0046-update-the-trade-cvs-between-releases.md) (superseded by this one), [ADR 0047](0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md) (the phrase bank), issue #868 (this decision), #866 (the baseline), #205 and #230 (the packs the bank replaces), #718 (the coach), #132 (the server); [ADR 0041](0041-keep-secrets-out-of-the-repository.md), [ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md), [ADR 0043](0043-keep-a-bounded-record-of-the-log-for-support.md), [ADR 0039](0039-keep-long-work-off-the-main-actor.md), [ADR 0045](0045-give-every-entry-of-a-cv-an-id-and-store-it-in-schema-2.md), [ADR 0029](0029-check-pull-requests-on-the-mac-mini.md), [ADR 0026](0026-keep-the-core-portable-to-android.md); [R3](../rules.md#r3-ports-belong-to-the-consumer-adapters-live-in-their-own-targets), [R4](../rules.md#r4-one-composition-root), [R7](../rules.md#r7-errors-are-typed-per-context-and-translated-at-the-boundary), [R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary), [R11](../rules.md#r11-platform-code-lives-only-in-adapters), [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema), [R17](../rules.md#r17-dependencies-come-in-through-the-initialiser), [R18](../rules.md#r18-pure-targets-stay-portable-to-android), [R19](../rules.md#r19-long-work-never-runs-on-the-main-actor)

## Context

- **The phrase bank must grow without an app release.** [ADR 0047](0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md) replaces the whole CVs of the trades with a bank of ready lines, and the owner wants it behind an interface of ours that can be extended between releases (2026-12-27).
- **ADR 0046 chose Apple-hosted asset packs** for the whole CVs (2026-12-20); nothing of it is built. Each publication passes App Review and needs the owner's yes; it reaches iOS and macOS only; it needs a downloader extension and an app group; and on its signing screen the owner reads every changed form.
- **The bank is another kind of content:** thousands of lines per market, an estimated 1 to 3 MB compressed per market (not measured), growing by batches. The owner cannot read every line of a publication.
- **The app makes no network request of its own today,** as its privacy texts say ([store listing](../../release/store-listing.md)). The [privacy policy](https://prestocv.app/privacy.html) (version of 2026-12-25) says that the app makes no network connections, and that a future version that sends data anywhere will ask for consent first.
- **Two free static hosts are at hand** (their pages, read on 2026-12-27):
  - **The pages of a public repository** (GitHub Pages), on the service that holds the data repository. The visitor's "IP address is logged and stored for security purposes" ([What is GitHub Pages?](https://docs.github.com/en/pages/getting-started-with-github-pages/what-is-github-pages)). A site may hold 1 GB and has a soft limit of 100 GB of traffic a month, and the service is not meant as free hosting for an online business or a commercial software service ([limits](https://docs.github.com/en/pages/getting-started-with-github-pages/github-pages-limits)).
  - **The content network that serves the site's pages** (Cloudflare). It receives the visitor's IP address, as the privacy policy says. Requests for static files are free and unlimited ([billing](https://developers.cloudflare.com/workers/static-assets/billing-and-limitations/)). Its account shows its customer, for at least the last 30 days, the requests, the bandwidth, the unique visitors and the requests by country ([zone analytics](https://developers.cloudflare.com/analytics/account-and-zone-analytics/zone-analytics/)).
- **The same company answers for the names of the project's domain** (its name servers, read on 2026-12-27). It shows its customer, for the last month, the lookups of each name: how many, when and from which address ([analytics](https://developers.cloudflare.com/dns/additional-options/analytics/)). A lookup comes as a rule from a resolver, such as an internet provider's, and not from a device.
- **Apple's App privacy details** ([read on 2026-12-27](https://developer.apple.com/app-store/app-privacy-details/)): to collect is to send data off the device so that the developer or its partners can access it "longer than what is necessary to service the transmitted request in real time". Its examples: an IP address sent on a server call and not retained need not be disclosed, and a developer who collects and stores IP addresses declares the data types by how they are used. The partners it speaks of are those whose code is integrated into the app.
- **Where agents work:** the owner's desktop and the Mac mini ([ADR 0029](0029-check-pull-requests-on-the-mac-mini.md)). None runs on the owner's iPhone or in the macOS account of the owner's MacBook that agents never use. Agents can write the repositories and the site.
- **The owner's decisions,** cited below by number. Each takes the place of the decision of the same number in ADR 0046: D3 and D4 word for word, the others as changed on 2026-12-27.
  - **D1.** The channel is our own site: public static files over HTTPS, which the app fetches so that it need not carry the whole bank from the start.
  - **D2.** Only what the owner approved is published, never automatically, and only the owner signs. The owner approves a publication on the report of its checks and a sample of its lines, not line by line.
  - **D3.** The signing key is a non-exportable Secure Enclave key on the owner's iPhone, in a small signing app; the payload goes in and the signature comes out by AirDrop.
  - **D4.** Recovery is a paper key, pinned in the app, that signs only root messages.
  - **D5.** The download is a choice of architecture, made to keep the app light: content comes in, and the app sends nothing the person wrote and no identifier. No consent step and no device authentication. The App Privacy answer stays "Data Not Collected", on the project's reading of Apple's definition. The privacy policy says that the app downloads public files, from which host, and what that host sees.
  - **D6.** No publication waits for App Review: the owner's signature releases it.
  - **D7.** The question words stay in the app's catalog; the app downloads a whole market, never one trade, and sends nothing the person wrote and no identifier; the bundled bank stays the baseline; hosting is free first ([vision](../../product/vision.md), principle 7); our code is Swift.

## Decision

### 1. The channel: static files on our site

- **The site serves the bank under one path per format and generation,** `/bank/f<format>/r<generation>/`, such as `/bank/f1/r1/`, for the manifest's format and the recovery key's generation (section 3):
  - `manifest.json`, the signed manifest of every market (section 2);
  - `files/<sha256>.json`, each file it names, which never changes under its name;
  - `root/<epoch>.json`, every root message of the generation (section 3).
- **The interface is this set of paths.** There is no query, no parameter and no server of ours, so a request says nothing of the person beyond the market of the file it asks for.
- **The address is a name of the project's own domain,** pinned in the composition root ([R4](../rules.md#r4-one-composition-root)); no file or message of the bank can change it. The host behind the name can change without an app release.
- **The host** is static and free, and gives the project no log and no figure of the requests. The first one is the pages of the data repository, which the name reaches straight, with no content network in between: the one that serves the site's pages would show the project counts of the requests (Context). A change of host keeps this rule, or the privacy texts change first (section 9). The lookups of the name are another matter: the project can see them wherever the files are (section 9).
- **Taking it,** over HTTPS only, with the system's TLS and no pinned certificate, since the signature decides (section 3):
  - first the root messages above the device's epoch, one request each until one is missing;
  - then `manifest.json`, whole at each check: the app sends no validator of an earlier answer (`ETag`, `Last-Modified`), since a host could give each device its own and know the device again by it;
  - then the files of its markets that it lacks and can use (section 5).

  Each answer is read up to its limit plus one byte, so a larger one is refused unparsed. A file is kept only when its bytes match its entry's length and SHA-256.
- **A request shows nothing that HTTP does not need:** no cookie, query, identifier or account, and no validator of an earlier answer; a fixed `User-Agent` that names only the app, and a fixed `Accept-Language`. Each refresh has a session of its own, which stores no cookie and keeps no cache: nothing the host sent in one refresh may come back to it in a later one. The app follows no redirect to another host.
- **The site is an untrusted channel** ([R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary)). Whoever can write the site, its repository or its domain's records can change what it serves, so nothing is used before the checks of sections 3 and 5.
- **A publication adds the new files first, then the root messages, then the manifest,** and removes afterwards the files the manifest no longer names. The site holds exactly the manifest, the root messages and the files the manifest names.
- **A format an older app cannot read** is a new format under its own path; within a format the reading is strict.
- **Retiring a path.** A path whose last message is a `stop` stays served at least 24 months; the residual risk is a device offline longer, which keeps its last state.

### 2. The manifest and its signature

- **The envelope:**

  ```json
  { "payload": "{\"format\":1,\"epoch\":1,\"version\":12, … }", "key": "<key id>", "signature": "<base64 of 64 bytes>" }
  ```

  The payload is the manifest's JSON as a string; its signature is checked over its exact bytes before parsing, so no canonical JSON is needed and the parser never reads unsigned text.
- **The signed bytes** are `PrestoCV phrase bank v1`, a line feed and the payload's UTF-8 bytes (`PrestoCV phrase bank root v1` for a root message). The **fingerprint**, the manifest's identity, is their SHA-256 in lowercase hexadecimal, shown to a person in groups of four.
- **The payload:**

  ```json
  {
    "format": 1, "epoch": 1, "version": 12,
    "previous": "<the fingerprint of version 11>",
    "source": "<the commit of the data repository it was rebuilt from>",
    "files": [{ "market": "it-IT", "part": "curated", "revision": 3, "schema": 1,
                "sha256": "<64 lowercase hex>", "bytes": 482113 }]
  }
  ```

  - `version` counts the epoch's manifests from 1; `previous` is the fingerprint of the epoch's previous manifest, and JSON `null` for version 1: each signing key starts its own chain (section 3).
  - `files` lists the files of the approved list (section 8). A market's bank is its parts, today `open` and `curated`, the two layers of ADR 0047; a market and part's entries stand newest first, so that an older app version can take an older revision, and a device that waits for the newest can go on with the one it has (section 5). `revision` grows with each approved change of that market and part.
  - No entry field can change for the same hash: a revision never names other bytes nor a hash another revision, and the file holds its market, part, schema and `minimumBuild` (the lowest app build that may use it), which its hash covers.
  - Nothing in the payload names a signing key.
- **ECDSA on P-256 with SHA-256,** which the Secure Enclave keeps and CryptoKit and swift-crypto verify, as raw 64 bytes (r, s). A key's **fingerprint** is the SHA-256 of its 65-byte X9.63 public key, the 64 hexadecimal digits a person compares; its id, their first 16, only labels an envelope. The random number of a signature comes from the Secure Enclave or OpenSSL, never our code; a signature can be altered into another valid one, so none serves as an identity.
- **Limits,** pinned by a test and checked before parsing by the device, the bundle's test, the signing app and the tool: a manifest 320 KiB, for at most 1,000 entries; a root message 96 KiB, for a `stop` of 1,000 hashes; a generation's chain 8 MiB, of which a device counts what it has, the messages above its release's epoch. The limits of a file, of a market and of the store are set by the code pull request from the sizes the first build of the bank measures, each above the most the rules allow.

### 3. Trust

- **The app pins** ([R4](../rules.md#r4-one-composition-root), [R17](../rules.md#r17-dependencies-come-in-through-the-initialiser)), none of it secret: the recovery public key and its generation, its release's epoch, and that epoch's signing public key. A release is cut only when its newest root message is a `key` and its bundled manifest is of that epoch, which its check verifies.
- **The signing key** (D3) is made by the signing app (section 8) in the Secure Enclave of the owner's iPhone alone, with `privateKeyUsage` and `biometryCurrentSet`: only the face enrolled when it was made can sign, not a passcode seen over the owner's shoulder; a new Face ID enrolment ends the key (row 5).
- **Root messages,** in an envelope like a manifest's, signed by the recovery key (D4, section 8):

  ```json
  { "format": 1, "epoch": 2, "action": "key", "key": { "id": "<key id>", "publicKey": "<base64 of 65 bytes>" } }
  { "format": 1, "epoch": 3, "action": "stop", "approved": ["<64 lowercase hex>"] }
  ```

  One chain per generation, which the site holds whole: `root/1.json` is the first signing key's `key`, and each later message raises the epoch by exactly one, so an exposed recovery key cannot move a device to the highest epoch at once. Every change of signing key is a `key`, naming a key no earlier message named. A `stop` names the files that stay approved, hashes of the approved list. A chain is bounded by size, not count: preparing a `key` that would leave no room for a full `stop` is refused. The publishing tool, which has the whole chain, refuses a `key` that names an earlier message's key; a device, which has only the messages above its release's epoch, does not check it.
- **A device's trust state:** its generation; the root messages above its release's epoch, which give its epoch (the higher of theirs and its release's) and its key; the manifest it accepted; and its **floor**, the highest (epoch, version) it accepted, epoch first, with version 0 for an epoch with no manifest, never below the bundle's, and the fingerprint of the manifest at it (none at version 0).
- **One rule: a device uses the files its current list names, nothing else.** The **current list** is the newest, by (epoch, version), of the bundled manifest, the accepted one and the last `stop` (version 0 of its epoch), which keeps the bundled manifest's entries whose hashes it names. A file is withdrawn by being left out, with no withdrawal list; the floor alone prevents going back. The safe failure is fewer ready lines for a market, or none, never a file no current signature names.
- **States and events.** This table holds every rule on epochs, versions and keys.

  | State or event | The device | The signing app | Limits; failure |
  |---|---|---|---|
  | **1. Bootstrap:** a fresh install; the first manifest ever | Its pins; the bundled manifest, read strictly (section 4), as its current list; the bundle's floor. | Signs with a key only after importing the `key` naming it, checked with its pinned recovery key; that key's first manifest: version 1, `previous` `null`, against an empty set. | A failing bundle is not released (section 4). |
  | **2. Publish** | A manifest of its epoch, by its key, above its floor, or at it only with the floor's fingerprint, which becomes its current list. | Its key's epoch, its last `version` plus one, its last fingerprint as `previous`. | Section 2's limits. A failing manifest is refused whole; a failing file alone is skipped (section 5). |
  | **3. Planned key change:** a `key`, one epoch up | The `key` with the site's manifest of that epoch, at any version, in one switch. | A new key, as in row 1. | Without a passing manifest, nothing changes until a refresh brings both. |
  | **4. `stop`, and the restart** | A `stop` at once, alone: nothing downloaded is used, only the bundled files it names. No manifest until a `key` one epoch up, as in row 3. | Nothing more from the stopped key; the restart is a new key. | At most 1,000 hashes; the site serves no manifest until the `key`. |
  | **5. A phone lost, stolen, reset or replaced, a changed Face ID; a suspected misuse** (a mistaken signature, a tampered signing app, coercion) | Row 3, after a `stop` when misuse is suspected. | No trusted baseline: the last manifest may be the misused one, and any copy reaching the new phone passed where agents run. The new key starts empty, so its first manifest is approved as a first publication: the report of the whole bank, and a sample of every market that the signing app draws. | The owner checks the new key's fingerprint before signing its `key` (section 8). |
  | **6. Catch-up:** missed publications or epochs | The root messages above its epoch, in order, each verified and one epoch up; each `stop` at once; the `key`s after the last `stop` only with the site's manifest of the last `key`'s epoch, at any version. The newest manifest replaces any missed. | — | The chain ends at the first failing or missing message, or where it would pass 8 MiB: the `stop`s before it apply, the `key`s wait, that is, they apply only if their last one's epoch has its manifest in this same check, and are read again at the next. |
  | **7. A stored state lost, corrupted or unreadable** | The newest state file that verifies and is not below the keychain's floor (section 6), never an older copy, that is, one below that floor. With none: the bundle, as in row 1, when there is no floor or its manifest is not below it; else no ready line until a refresh reads the site again and rebuilds the current list from it and the bundle, not below that floor. At the floor, only the manifest of the keychain's fingerprint passes. | — | A typed error; the refresh comes at the coach's next start. |
  | **8. A release with a new recovery key** (the paper one lost or exposed, or its chain full) | A new generation and path: the old state and keychain item are dropped, and the device starts as in row 1. | Rebuilt with the new recovery key; its key is named by the new chain's `root/1.json`. | Older app versions keep the old path; one whose recovery key was exposed gets a last `stop`, then is retired (section 1). An older app version that finds the floor of a later generation gives no ready line until the app is updated; a state that says it is of one is refused as corrupted (row 7), since nothing signed says so. The keychain item is trusted with its generation; a state file is not. |

- **The checks, in order** ([R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary)): each answer's size; each root message, within the chain's 8 MiB: its envelope, recovery signature and payload (`format` 1, `epoch` the next, a `key`'s 65-byte public key on the curve and matching its id, a `stop`'s hashes, at most 1,000, none twice); the manifest's envelope (key id `^[0-9a-f]{16}$`, a 64-byte signature) and signature by the epoch's key; then its payload: `format` 1; `epoch` and `version` as the table says; `version`, `revision`, `schema` whole numbers from 1 to 2⁵³−1; `market` `^[a-z]{2}-[A-Z]{2}$`; `part` `^[a-z0-9-]{1,32}$`; each hash `^[0-9a-f]{64}$`, `previous` `null` exactly when `version` is 1; `source` `^[0-9a-f]{40}$`; sizes from 1 to the file limit; at most 1,000 entries; no hash twice; a market and part's entries in falling revision order. An unknown key, or a key twice in one object, is refused. A payload that breaks a rule is refused whole; an entry of a market, part or schema this version does not know, matching the patterns, is skipped.
- **No expiry.** Whoever can write the site can publish nothing, or serve an older signed state to a device whose floor is below it, such as a fresh install: that is accepted. The app keeps approved content, and each release raises the floor to its bundled manifest and its epoch.
- **A misused signing key** is of use only to someone who can also write the site. Until a root message arrives they can publish files that pass every check but hold false or offensive lines, leave files out, and publish a huge version. A `stop` undoes all three once the site serves it, and so does a release cut after the key was changed, which pins the new epoch. Every line stays a proposal that the person reads before ticking it.

### 4. Which file an app version uses

- **An entry is usable** when this version reads its schema, its file is on the device or in the bundle, its build is at least the file's `minimumBuild`, and the file passes section 5 and was not set aside.
- **A line's tokens.** The slot of a gap, and any condition the bank's format keeps, is a token of `TokenKinds`, the list closed in code whose question words are in the app's catalog (D7). A token keeps its meaning for ever. A line with a token this version does not know is left out, alone.
- **The bundle carries a signed manifest,** beside its files named by hash, and uses only the files it names; it takes the place of #866's list of hashes in the app. Tests and the release check verify its signature; the device reads it with the same strict reader without checking it again, since it comes inside the app Apple signed.
- **Until the signed manifest arrives with #868,** the bundled files are held by `approved.json` beside them, the owner's list of their SHA-256, which the tests and the archive's check compare, and on the device by the app's own signature. A bundled file has at most 1 MiB, checked before it is parsed; the first, Italy's `curated` part, has 232,090 bytes.
- **What the bundle holds.** The app does not carry the whole bank (D1): the bundle holds every market's `curated` part, and an `open` part only where its measured size is small, which the code pull request decides. A market's other files come with its first refresh.
- **Per market and part,** the app takes the first usable entry of its current list, newest first; with none, that part gives no lines.
- **A file whose hash equals a bundled one is read from the bundle.**
- **The coach reads the bank through its own port** (#718), which the composition root implements with the current list. A downloaded file on which the reader fails is reported through it, logged with a typed code and set aside by hash; its market and part take the next usable entry.

### 5. Refresh and the checks on the device

- **Only while the coach is used,** with no question and no notice (D5). People who never open it download nothing, and the app makes no request in the background. At a start of the coach the app
  - checks the site, its root messages and its manifest, when its last successful check is over a day old, and after a failed one not before an hour; a stored time later than the clock's is ignored, so the check is due;
  - takes, for each part of its markets, the file of the newest entry of the current list whose schema this version reads, unless the device has it or set it aside; when that file proves unusable (section 4), the next entry's.

  The coach does not wait: the lines the device has show at once, and the rest when it arrives.
- **Whole markets, never a trade** (D7): every part of the market of the CV the person is writing with the coach, and of the markets of the CVs they made with it, whatever their trades. The host can tell which markets an address took, never which trade.
- **Low Data Mode is respected:** no download on a constrained path (Network framework); cellular is allowed. **Bounded:** cancelled when the app leaves the foreground, and a file not finished is taken again; off the main actor ([R19](../rules.md#r19-long-work-never-runs-on-the-main-actor)); one refresh at a time.
- **Every file is checked before use:** its size and SHA-256; a strict reading by the bank's reader, with its entry's market, part and schema and a `minimumBuild` from 1 to 2⁵³−1; and the text rule on every line and name.
- **The text rule** is one piece of code, so that the pipeline, the bundle's test, the signing app and the device refuse the same files:
  - Unicode NFC: a text NFC would change is refused, never normalised (standard library only, [R18](../rules.md#r18-pure-targets-stay-portable-to-android)).
  - Only letters of the market's scripts (a closed list per market in code: Latin for today's seven), digits, the space, French typography's no-break spaces and a closed list of the markets' punctuation in code: no control, format (bidirectional, zero-width), private-use or unassigned character, no `<`, `>`, `\` or backtick.
  - No address: no `@`, `://` or `www.`, and no dot between two letters or digits, with every gap of a line replaced by a letter and again by a digit.
  - A line or a name has at most 300 characters.

  No check catches a false claim in plain words: that is for the pipeline's checks, the panels and the owner's sample (section 8), and it is why a line is only a proposal.
- **A line's `source`,** never shown as an address, matches its origin's pattern, pinned per origin in code: ESCO's occupation or skill URI, O*NET's occupation code, ROME's code, the Canadian unit group's code, the British profile's name after `ncs:`, and `prestocv` for a line written for the bank.
- **The outcome is per file,** as each file is signed alone. A file that matches its hash and fails a check is set aside by hash for this build of the app, since the same bytes would fail again; it is logged with a typed outcome naming its market, part and check. One that passes but asks for a newer build stays on the device for the version that can use it. Either way its market and part take the next usable entry.
- **A file not received** is another case: no connection, a refresh cut short, a file the site does not serve, bytes off their length or hash. Nothing of it is kept, and it is asked again at the next start of the coach. Until it arrives, its market and part use the next usable entry, an older revision that the list still names (section 8); with none, that part gives no lines. So an ordinary publication takes no line from a device that has the revision before it, and a correction takes effect when its manifest arrives, before its file does. Whoever holds a file back can leave a device with fewer lines, never with a file the current list does not name.
- **A file the site answers it does not have** tells that the device's list may be old: the app then checks the site, whatever the time of its last check, once in that start.
- **A check is successful** when the device has a current list, the site gave every answer it was asked for, no root message and no manifest was refused, and the state and the floor are written; any other check that ended is a failed one. With no current list a check is due at every start, whatever the times say, since only the site ends that. A check cut short by a cancellation is not a check made: its time is not kept, and the next start checks.
- **Of a part whose newest file did not come, no older file is asked for:** the device goes on with the ones it has, and asks for the newest again at the next start.
- **The switch.** A manifest that passes becomes the current list at once: the state is written by atomic rename, then the keychain item (section 6), and the files the new list does not name are removed, then or at the next load. Each file comes on its own and is written under its hash only when whole and matching; once it is usable, the older files of its market and part are removed, so the store does not grow with the publications. A manifest or a root message that fails its checks changes nothing by itself (section 3, row 6). Each outcome is a typed code ([R7](../rules.md#r7-errors-are-typed-per-context-and-translated-at-the-boundary)), and a `CancellationError` passes through unchanged.

### 6. Where the downloaded bank is stored

- **A folder of its own under Application Support,** away from the CVs and the support record, its path from the composition root; not `Caches`, which the system may empty. Excluded from backup; protected until the first unlock (`completeUntilFirstUserAuthentication`), the system's default.
- **It holds** the files, named by hash, and a state, versioned and read strictly ([R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema)): the root messages, the envelope of the accepted manifest, the hashes set aside with the build that did it, and the times of the last check and success, from the injected clock. Epoch, key, floor and current list are derived from the signed messages, never stored bare in it; at each load every envelope is verified again, and each file is hashed when read.
  - The hashes set aside and the times are in a file of their own, apart from the signed messages, since each write of the state replaces it whole and erasing the person's data removes only them. The times are whole seconds, rounded down. One that is lost or damaged costs a check of the site and the download of a file set aside, never more.
  - A damaged file of the state or of the times is written over, with no quarantine, since the site gives all of it again. One that cannot be read now, or that a newer version of the app wrote, is left as it is (R12).
  - The files the new list does not name stay while neither the state nor the floor could be written: the next launch then finds the list before it, whose files must be there.
- **The floor, apart from the files:** a keychain item, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, never synchronised, holds the generation and the floor with its fingerprint. It is written after each state, and raised by a load that finds a newer state that verifies; row 7 of section 3's table says how a load uses it. It is raised also when the write of that state fails: the next launch then finds nothing at the floor and offers no ready line until a refresh. That is right, since the older state and the bundle may name files a `stop` or a newer manifest withdrew.
  - **Open, for the pull request that brings the keychain:** what a device does with a floor that is there and does not read, as opposed to one that is locked for now. Until that is decided it offers no ready line, and nothing ends that.
- **The app's sandbox is the boundary:** whoever can write the container can change the app, so these checks catch corruption, not an attacker. The state is written in turn to two files, each by atomic rename.
- **Erasing the person's data removes the downloaded files, the hashes set aside and the times,** which tell the markets and the moments of the person's use. The signed messages and the floor stay: they tell nothing about the person, and a device never goes back.

### 7. A CV the person already made never changes

- **A refresh has no port to the CVs.** A line the person ticked is copied into the CV with its id and its source ([ADR 0047](0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md)), so no publication changes a CV.
- **The CV records the hash of the file a line came from,** in the field schema 2 has for a form's hash ([ADR 0045](0045-give-every-entry-of-a-cv-an-id-and-store-it-in-schema-2.md)). When the current file of that market and part no longer holds the line, the CV's screen may show a neutral note on it, never while the trust state is being rebuilt (section 3, row 7) or while that part waits for a file (section 5).
- **The lines the coach offers are read from the current list at each start.** A line offered and not yet ticked that the current file no longer holds is offered no more.

### 8. Publishing and signing

- **The data repository is the source.** The lines live there as text a person can read and compare, with the built files, the approved list and the signed manifests. `approved.json` on its `main` is the only source of what a manifest lists: each file's market, part, revision and hash. It keeps an older revision while app versions in use bundle it or cannot use the newer one, so that a `stop` still names it; it keeps the revision before the newest, for the devices that wait for the newest file (section 5); and it loses a file to withdraw it. A correction of wrong content, or of a `minimumBuild` too low, drops the older revisions: older apps lose that part until they update, and a device shows no line of it until the corrected file arrives. A release of the app bundles the files of one signed manifest, copied byte for byte.
- **A publication:**
  1. **The content pull request** adds, changes or removes lines. The pipeline's checks of ADR 0047 run on it, and the tool writes its **report**: per market and part, the lines added, changed and removed, by origin; the result of each check; the panels' results for the curated lines; and a sample of the lines. The owner approves the publication on the report (D2); the owner's yes is the merge.
  2. **The rebuild.** From the merged commit the tool writes the files, the same bytes at every run, the payload (`version` and `previous` as section 3's table says, keys in a fixed order, no spaces) and the **signing file**: the payload with every listed file the epoch's key has not signed, every one for a new key. Its fingerprint is posted on the pull request; the file goes to the phone by AirDrop.
  3. **The signature.** The signing app reads the file strictly, hashes every file against its entry, finds every listed file in the signing file or its last signed set, and runs the text rule on every line, so that what it counts and shows is what the bytes say. It accepts only what rows 1 and 2 of section 3's table allow, and no hash whose revision changed. Its screen shows, against its last signed set: every change to the entries; for each changed file the number of lines added, changed and removed; and a sample of those lines that the app itself draws, with more on request and a search. The owner compares the numbers with the report's, checks the fingerprint against the pull request's, and signs with Face ID; the signature returns by AirDrop.
  4. **The signature pull request.** The tool builds the envelope, refusing a signature the epoch's key does not verify or a payload that is not the rebuild of its `source` (the pull request's checks repeat both), and commits it.
  5. **The site.** The publication copies the files and then the manifest to the site (section 1), and the monitor reads the live site.
- **The signature is the content authority.** Agents and scripts run the report, the rebuild, the envelope, the copy to the site and the monitor, which need no key. Files the owner did not sign change nothing on a phone, whoever writes the site.
- **The signing app,** an iOS app with its own Xcode project and bundle id, outside the release workflows:
  - pins the recovery public key and generation; holds one key at a time, made when the owner asks, deleting the old; shows its fingerprint in groups of four;
  - signs as step 3 says, each signature with a fresh `LAContext`, so one Face ID signs one payload, and keeps what it signed as its last set;
  - imports only what section 10 lists, with no network request, outside package or build script, which source checks hold.
- **Nothing trusted is built where agents run.** The owner builds the signing app in the MacBook account agents never use, from a fresh clone at a reviewed commit checked against the merged pull request, and installs it with Xcode and development signing, never through TestFlight; its code gets the full review, the final gate included.
- **Its lifecycle.** The key's wrapped representation (`dataRepresentation`, usable only by this phone's Secure Enclave) stays in the keychain, `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly`. Before the yearly development profile ends, the owner reinstalls the app over itself, same team and bundle id, keeping the item. Deleting the app, a new team, bundle id or phone, removing the passcode or a new Face ID enrolment loses the key (row 5), as the app's first screen says.
- **The recovery key (D4) uses standard tools,** never a binary of ours, which, built where agents run, could print a predictable key: OpenSSL 3 on a live Linux image checked against its signed checksums, started with no network, its files in memory. The commands are in the [recovery key runbook](../../maintainers/phrase-bank-recovery-key.md); the rules:
  - the paper, in two places and never typed into a networked machine, holds the private key's 32 bytes and the public key's fingerprint; a key rebuilt from it is used only when its fingerprint matches the paper and the pin;
  - the owner reads each root payload offline before signing; for a `key`, all 64 digits of its key's fingerprint, computed by OpenSSL, must equal the signing app's;
  - the tool converts the DER signature to raw (r, s), refusing a DER that is not strict (one sequence of two minimal positive integers, nothing after), verifies it with the pinned recovery key and makes the envelope.
- **The monitor** reads a published set with the device's rules. On the folder a publication is copied from, it fails when the set holds a file the manifest does not name or lacks one it names. On the live site, which gives no list of its files, it fails when the manifest, a root message or a named file is not served with its bytes, or when a root message above the last is served. It runs after each publication; the files are public, so it needs no secret.
- **The tool verifies and hashes with swift-crypto** (`Crypto`, Apple's package with CryptoKit's API, pinned), since Foundation on Linux has neither; the app gains no dependency.

### 9. Privacy

- **Nothing the person wrote leaves the device, and no identifier** (D5). The app fetches public files that are the same for everyone who uses a market, and only while the person uses the coach (section 5). A request carries no cookie, no account, no validator of an earlier answer, no identifier of the person, the device or the installation, and no trade (section 1).
- **What the host sees** is what any website's host sees: the address the request comes from, its time and its path, hence the market. It logs addresses for security, under its own privacy policy.
- **What a network sees.** Whoever runs the network the device is on, such as an employer or a provider, can see the name of the bank's host, hence that the app is in use, as with a visit to the site. The path travels encrypted, but the size of a download can give the market away, since the manifest lists each file's size; and a network that opens the encrypted traffic of the devices it manages reads the path too.
- **The project receives nothing from the files' host:** it runs no server, asks for no log, and uses a host that gives it no log and no figure of the requests (section 1).
- **What the project can see** is the lookups of the bank's name, in its domain's account (Context): how many, when, and the address each came from, as a rule a resolver's and not a device's; never a path, a market or a file. A resolver keeps an answer for a while, so there are fewer lookups than requests. The privacy policy says so (last bullet).
- **No consent step** (D5). The owner reads the privacy policy's promise to ask before the app sends data as a promise about what the person writes and about data on them, and a download sends neither. The policy says what its promise covers, and names the address a request comes from, in the release that ships the download (last bullet); the vision's principle 3 says, from this record on, what a download carries.
- **"Data Not Collected" stays** (D5), on the project's reading of Apple's definition in Context: neither the project nor a partner whose code is in the app can access a download's request once it is served, and the lookups the project can see name no person. It is a reading, not Apple's word on this case: the host does keep the address in its own logs. The reading is checked again, against the host then in use, before the release that ships the download is submitted; if it does not hold, the App Privacy answers change in that submission.
- **No device authentication** (D5): App Attest would send a key id that identifies the installation and needs a server; the files are public and signed.
- **The log** records outcomes as codes ([ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md), [ADR 0043](0043-keep-a-bounded-record-of-the-log-for-support.md)): a market, a part and a check, nothing the person wrote.
- **Before the release that ships the download is submitted,** the privacy policy changes, because its sentence that the app makes no network connections would no longer be true, and its promise to ask before the app sends data then says what it covers. Its "What the app sends" says, along these lines: "Nothing you write. When you use the coach, the app downloads its ready lines from our site: public files, the same for everyone who writes a CV for the same country. The request carries nothing you wrote and no identifier of you or of your device. The company that hosts these files (GitHub) receives your IP address and the usual technical data of a web request, as for any website, under its own privacy policy. The company that answers for the names of our domain (Cloudflare) shows us how often the name of that site is looked up and from which address, as a rule your internet provider's and not yours. PrestoCV keeps no log and receives nothing about who downloads." The store listing's sentence on network requests and the notes for App Review change with it. The privacy manifest gains no tracking domain and no required-reason API: the store keeps its own times, uses no `UserDefaults`, and reads files with a byte cap, not a size query.

### 10. Targets and edges

- **The ports** of the bank's updates ([R3](../rules.md#r3-ports-belong-to-the-consumer-adapters-live-in-their-own-targets)): a source of the site's answers (a root message, the manifest, a file, each within a byte limit); a P-256 check and SHA-256; the store; the floor; the baseline (the bundled manifest and files); the build number; a clock. Each is `Sendable`, `async` where it touches the network or the disk, and lets a `CancellationError` through. No port takes a trade.
- **The app.** The composition root alone makes the source, the store and the floor (R4). The app's workflow ports gain a refresh, called at the coach's start, which logs and never throws. The app gains no background mode. File protection, backup exclusion and the keychain stay in their adapters ([R11](../rules.md#r11-platform-code-lives-only-in-adapters)).
- **The roles for `modules.md`.** The code pull requests name the targets and add each row with the target or edge it brings:

  | Role | Platforms | May import |
  |---|---|---|
  | Domain: a line, a file of the bank, its strict reader, the text rule | iOS, macOS, Linux, Android | Foundation |
  | Domain: manifests, root messages, trust, choice and checks of files, refresh, current list | iOS, macOS, Linux, Android | the bank's domain, Foundation |
  | Adapter: the store | iOS, macOS, Linux | the updates' domain, Foundation, Synchronization |
  | Adapter: the floor | iOS, macOS | the updates' domain, Foundation, Security |
  | Adapter: the site's answers, CryptoKit, the network path (Low Data Mode) | iOS, macOS | the updates' domain, Foundation, CryptoKit, Network, Synchronization |
  | Adapter: the baseline | as the bundle today | adds the updates' domain |
  | The app's workflow ports: one more port | unchanged | unchanged |
  | The composition root: edges to the targets above | unchanged | adds them |
  | The signing app, outside the release workflows | iOS | SwiftUI, CryptoKit, LocalAuthentication, Foundation, the two domains |
  | Tool library: report, files, manifest, signing file, root messages, monitor | tool | Foundation, the two domains |
  | Tool edge: signatures and hashing | tool | adds `Crypto` |

### 11. Out of scope

The question words online; anything per person; a server and any interface with queries (#132); the norm lists and the qualification questions online (a misused key could bring its own); the designs and the examples, each free to reuse this format; a screen about updates; a refresh in the background; the apps of other platforms, which the same files and rules can serve.

## Consequences

- **Easier.** The app stays light, since it fetches a country's lines when they are needed. A publication reaches a person at their first start of the coach once a check is due, at most about a day after it is on the site and with a connection, on any platform, with no App Review, no downloader extension and no app group. The files are public, so anyone can check a publication, and the monitor needs no secret. A lost or misused key needs a root message, not a release; one wrong file stops only its market and part.
- **Harder.**
  - A new party, the files' host, sees the address of each device that refreshes, and the project can see the lookups of the bank's name. The privacy texts say both; D5's reading has to hold at submission.
  - The network a device is on, such as an employer's, sees the name of the bank's host, hence that the app is in use, as with a visit to the site, and can often tell the market.
  - The app is no longer complete without a connection: the files of a market that the bundle does not hold need one download before they work offline, and until it ends the coach knows only the bundled lines of that market that the current list still names (what it shows meanwhile is for #718).
  - A correction, a withdrawal or a `stop` reaches a device at its first start of the coach more than a day after its last successful check, and the lines the device has show until it is read. From then until the corrected file arrives, that market and part show no line. A device that missed more than one publication may wait in the same way.
  - Nobody outside the project sees a publication before it reaches phones. The checks, the panels, the owner's sample and the signature are all there is, and the owner reads a sample, not every line: a false or offensive line can pass. It is then a proposal that a person reads before ticking, and the next publication withdraws it.
  - The site becomes part of the product: while it is down or over its limits, the app keeps what it has and gets nothing new.
  - Each publication takes two pull requests and a signature on the phone; the owner keeps the phone and the paper key.
  - The app gains its first downloads and a keychain item. Failing safe leaves a market with fewer lines, or none: where no listed revision suits an app version, while a corrected file has not arrived, under a `stop` not naming its bundled files, and after a lost state with the bundle below the floor, until a refresh.
- **Cost and scale** ([vision](../../product/vision.md), principle 7). Hosting costs nothing with no users and with 1,000. What grows is the bytes served: a person takes a market once, an estimated 1 to 3 MB at most, then only the files that changed. A check costs the whole manifest, an estimated 5 to 10 KB for seven markets: the price of sending no validator.
  - 1,000 people: 1 to 3 GB in their first month.
  - 100,000 who take a market in one month: 100 to 300 GB, above the first host's soft limit of 100 GB a month.
  - What limits it: past a host's limit, downloads fail and the app keeps what it has. The files are named by hash and signed, so any static host or content network can serve them, and the name is ours: the host changes with a record of the domain, with no release and no change of the trust rules. The content network that serves the site's pages has no such limit; it shows the project counts of the requests, which the privacy texts would then say (section 1). Nothing is paid before revenue.
- **Tests.** Each rule has a test in the pull request that builds it, each row of section 3's table and its failure included. Named tests:
  - a request carries only the fixed headers and no validator of an earlier answer, stores no cookie, and follows no redirect to another host; two refreshes share no session; an answer over its limit is refused unparsed;
  - no request is made while the coach is not in use; a start of the coach within a day of a successful check asks the site only for files of its markets that the device lacks, and for one check when the site does not have one of them, and after a failed check for no root message and no manifest before an hour; with a stored time later than the clock's, the next start checks the site;
  - a session of the coach against a recording source asks only for root messages, the manifest and whole files of its markets, and none names a trade;
  - an unchanged manifest brings no request for a file the device has; a file not received (missing, cut short, bytes off their length or hash) is never kept in part and is asked again at the next start, and meanwhile its part uses the next usable entry, or gives no line when there is none;
  - swift-crypto's signatures, and a root message signed by the runbook's OpenSSL steps, verify with the CryptoKit adapter (test keys, never kept, ADR 0041); a DER that is not strict is refused;
  - a manifest and a `stop` at every maximum fit their limits;
  - the signing app refuses a file off its hash, a missing file, a wrong version or `previous`; on a fixture its numbers equal the report's, and its sample comes from the bytes it hashed; on the owner's phone, before the first publication, a reinstall with a renewed profile keeps the key;
  - both state files lost: at the floor, only the keychain's fingerprint passes; a corrupted newest state file brings back no older copy;
  - an offline reinstall uses a bundle at or above the keychain's floor, and offers no ready line with one below it;
  - a file the accepted manifest dropped stays unused after lost state, even if an older bundle names it; a failing newest entry never falls back to an unlisted earlier download;
  - catch-up over missed publications and epochs, an epoch's first manifest among them; a root message more than one epoch up is refused; past 8 MiB, the `stop`s apply and the `key`s wait;
  - erasing the person's data removes the downloaded files, the hashes set aside and the times, keeps the floor, and brings back no older state;
  - a `stop` or a publication that withdraws lines changes no CV: a CV with ticked lines reads the same before and after;
  - no CV shows the note while the trust state is being rebuilt or while its part waits for a file;
  - the text rule refuses the same lines in the pipeline, the signing app and the device;
  - the monitor fails on a folder with a file the manifest does not name, and on a folder or a site without a file it names, with other bytes under its name, or with a root message above the last.
- **Follow-ups,** in the code pull requests that need them: R8 (the site as untrusted input, entering only through the refresh), `modules.md`, `rules.json` and the security areas; the privacy policy, the store listing and the notes for App Review, in the release that ships the download.
- **Open technical checks,** for the code pull requests, none a question for the owner: that the first host's terms fit files that an app downloads, that it acts for the project under data-processing terms and that it gives the project no figure of the requests, or another free static host takes its place; that the name is verified with the first host, so that no other account can serve it; which headers the system adds that code cannot fix, and whether a new session still gives the host anything of an earlier one, such as a TLS session ticket; the sizes of the bank per market and what the bundle holds; Low Data Mode; no download at installation on macOS; how the site's publication puts the manifest last.

## Alternatives considered

| Alternative | Why not |
|---|---|
| Apple-hosted asset packs (ADR 0046) | No new party sees the address, but each publication waits for App Review and the owner's yes, reaches iOS and macOS only, and needs an extension and an app group. The owner chose our own site (D1). |
| The whole bank inside the app's releases | No download and no new trust rule, but every person would carry the lines of every country, most of them useless to them, a correction would wait for a release, and it is not the interface the owner asked for (D1). The bundle stays the baseline. |
| A server with queries, by REST or GraphQL (#132) | A query per trade tells the server the person's trade; a server has a cost and a state to run. Static files need neither (principle 7). |
| One file per trade | Smaller downloads, but the host would learn the trade behind an address. |
| Every market on every device | The host would not learn the market either, at about seven times the bytes. The owner chose a whole market. |
| No signature, trusting HTTPS and the host | Whoever writes the site, its repository or its domain's records would decide what the coach proposes. |
| The owner reads every line on the phone | Thousands of lines a publication; D2 is the report and a sample. |
| Ask the person before the first download | The app would stay silent on the network until a yes, at the price of a question that few people can weigh, and of corrections that never reach those who say no. The owner reads the download as architecture: content comes in, and nothing the person wrote goes out (D5). |
| A refresh a day in the background (ADR 0046) | A correction would be on a device before its next use of the coach. But every device would call the host each day, also when its person no longer uses the coach, and the app would need a background mode and its task. Lines are shown only in the coach, where a check at its start reaches them, at most about a day late. |
| The content network of the site's pages as the first host | No limit on traffic, but its account shows the project counts of the requests for 30 days, which the privacy texts would have to say. It is the fallback if the first host's limits are reached. |
| The first host's own address, pinned in the app | The project would see no lookup and guard no name. But a change of host would need a release, and the versions in use would keep the old address. |
| Ed25519, or ML-DSA | The Secure Enclave lacks Ed25519; ML-DSA is new in both libraries, with 3.3 KB signatures; a later format can move to it. |
| A signing key that may change the keys, or key changes only in releases | A misused key could lock the owner out; app versions that miss a release would stop updating. |
| A 90-day expiry of a manifest | It fails phones that cannot refresh; root messages already cover a misused key. |
| The Update Framework, whole | Online timestamp keys, no maintained Swift client; its hashes, snapshot, floor, root rotation and limits are taken. |
