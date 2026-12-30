# The diagnostic log

The import, the AI draft and the launch write what they did to one interface, `DiagnosticLogger`, which carries no CV content ([ADR 0030](architecture/adr/0030-log-through-one-interface-that-carries-no-cv-content.md)). In the app, the entry point sends every entry to the unified log of the device, under the subsystem `com.PigLardLord.prestocv`. This page says how to read that log, what it holds, and how to add a line to it.

## Reading the log

**On a Mac, from a device or a simulator:**
- Open Console, choose the device, and filter on `subsystem:com.PigLardLord.prestocv`.
- Console hides info and debug entries until you turn them on: Action menu, then Include Info Messages and Include Debug Messages.
- From Terminal, for a booted simulator:

  ```bash
  xcrun simctl spawn booted log stream --level debug --predicate 'subsystem == "com.PigLardLord.prestocv"'
  ```

**From a tester's device:**
- **A sysdiagnose:** the tester presses both volume buttons and the side button together for about a second. A few minutes later it is in Settings, Privacy & Security, Analytics & Improvements, Analytics Data, under a name that starts with `sysdiagnose_`, and the tester can send it.
- **With the device connected to a Mac:**

  ```bash
  sudo log collect --device --last 1h --output prestocv.logarchive
  log show prestocv.logarchive --info --debug --predicate 'subsystem == "com.PigLardLord.prestocv"'
  ```

**What the device keeps:** notice, error and fault entries are written to disk, so a sysdiagnose has them. Info entries stay in memory for a short while, and debug entries only reach a live stream. So anything a tester has to be able to send us is logged as a notice or above.

**Two formats, until the migration ends:** the legacy code still calls `os.Logger` directly, under the same subsystem and under `CVPDFExporter` for the exporter. Those lines read differently, and move to the interface with their code.

## What a line holds

Each entry is one line: its event, then its fields as `key=value`, in order. Console shows it as it is, with nothing hidden as `<private>`, because nothing private can reach it:

```
import.finished kind=pdf pages=2 characters=3120 sections=6 elapsed=412.6ms
```

**The event** is a `StaticString` written in code, such as `import.finished`: interpolating a value into it does not compile.

**The fields** are of a closed set of kinds:

| Kind | What it holds | Written as |
|---|---|---|
| `count` | an integer, such as the sections read | `sections=6` |
| `duration` | a `Duration`, measured with a `Stopwatch` on the injected clock | `elapsed=412.6ms` |
| `flag` | a Bool | `available=false` |
| `token` | a `StaticString` chosen in code, such as a case name the caller spells out | `kind=pdf` |
| `identifier` | a UUID, which says nothing about the person | `cv=6F1C…` |
| `error` | the type of an error, and its `logCode` when it conforms to `LoggableError`; never its description, which can hold the text that failed | `error=ImportError.noText` |

A new kind is reviewed for what it can carry, and added to the list of ADR 0030.

## The levels

| Level | Unified log | When |
|---|---|---|
| `debug` | debug | Detail for a live session. The device does not keep it. |
| `info` | info | A step finished, with counts and time. |
| `notice` | default | A decision the person would notice: a section not recognised, a claim withdrawn, the model unavailable. |
| `error` | error | A failure the person sees. |
| `fault` | fault | A state that should be impossible. |

One example of each. The first and the last are not in the code yet:

```swift
logger.debug(.importing, "import.columns", .count("columns", 2))
logger.info(.importing, "import.finished", .token("kind", "text"), .count("sections", 6), .duration("elapsed", stopwatch.elapsed))
logger.notice(.draft, "draft.claims", .count("checked", 4), .count("withdrawn", 1), .flag("unchecked", false))
logger.error(.importing, "import.failed", .token("kind", "pdf"), .error(error), .duration("elapsed", stopwatch.elapsed))
logger.fault(.draft, "draft.stage", .token("stage", "result"))
```

## What the app logs

The tables list every event the code writes; the source checks fail when the code and this page disagree.

### The import (category `import`)

| Event | Level | Fields | When |
|---|---|---|---|
| `import.file.notRead` | error | `reason` (`notReceived`, `noIdentity`, `releasedDuringRead` or `aboveTheLimit`), or `error` (`notTheFile`, or a system error by name, such as `ENOENT`) | The file the person chose could not be read: the screen never received it, its identity could not be taken when it came, the path no longer names that regular file, or it was let go while it was read. The import then fails with `fileNotRead`. |
| `import.file.releasedAgain` | notice | none | A file was let go twice, or one never received was let go; nothing else happens. |
| `import.file.copyNotDeleted` | error | `error` (`notTheFile`, `leftAside`, or a system error by name) | A copy the system made of the chosen file, in one of the app's copy folders, could not be deleted when the last import of that file ended. One line per copy. |
| `pdf.read` | info, notice when `words` is 0 | `pages`, `words` | PDFKit read the words of a PDF's pages. No word at all means a scan or a PDF of pictures, which the import then fails as `noText`, and the notice puts the reason in the support file. |
| `pdf.limit` | notice | `limit` | The PDF reader stopped at a bound of the reading: `bytes`, `pages`, `characters` or `words`. It throws that bound as a `LimitReached`, so `import.failed` names it too. |
| `pdf.style` | notice | `page`, `error` | PDFKit raised an exception while it built the style of a page (#428); the page is read as plain text, its words sized from their letters. `page` is the page's index and `error` the kind of exception: `StyleUnreadable.invalidArgument` or `.otherException`. A page PDFKit gives no attributed string for, with no exception, logs nothing. |
| `scan.read` | info | `pages`, `blank`, `words` | Vision recognised the words of a scanned PDF's pages, a PDF with no text layer (#167). `blank` counts the pages with no ink, which go to no recognition. |
| `scan.limit` | notice | `limit` | The text recognizer stopped at a bound of the reading: `bytes`, `pages`, `characters` or `words`. It throws that bound as a `LimitReached`, so `import.failed` names it too. |
| `import.recognized` | info | `pages`, `words`, `unsure` | A PDF with no text layer was read by the text recognizer: its pages, the words it read, and those it was unsure of (a confidence below 0.6). For support only: the import goes on whatever the count, as the recognizer's confidence does not follow how sharp the scan is (#677). |
| `import.sections` | info | one count per kind of section recognised, such as `experience=2` | The text was read into sections. |
| `import.unrecognised` | notice | `headings`, `unplaced` | A heading the vocabulary does not know, or text that no rule placed. |
| `import.finished` | info, notice when `sections` is fewer than 2 | `kind` (`pdf`, `scan` for the pages scanned with the camera, `linkedin` for LinkedIn's archive, or `text`), `pages` (a PDF or a scan only), `characters`, `sections`, `elapsed` | The draft is ready for the review. An import that places one section or none read almost nothing of the CV, which the support file should show. |
| `import.failed` | error | `kind`, `error`, `limit` (when a bound was reached, whether the core or the PDF reader found it: `bytes`, `pages`, `characters`, `words`, `lines`, `cells` or `steps`; for LinkedIn's archive `archiveBytes`, `archiveEntries`, `archiveFileBytes`, `archiveTotalBytes` or `archiveRatio`), `elapsed` | The import failed, and the person is told why. |
| `import.cancelled` | info | `kind`, `elapsed` | The screen went away while the import ran. |

The `import.file.*` events name no path and no file name: a file is only ever described by what happened to it.

The AI screen reads every text with the import before it asks for a draft ([ADR 0034](architecture/adr/0034-read-a-text-that-is-already-a-cv-with-the-import.md)), so the import's events, with `kind=text`, come before the draft's. When the import fails, or reads a text that is not a CV, the person is not told and the AI draft starts; the diagnostics of a TestFlight install then list a CV import before the AI draft.

### The AI draft (category `draft`)

A draft ends with one of `draft.finished`, `draft.cancelled`, `draft.refused`, `draft.rejected` or `draft.failed`; one asked for while the model cannot run ends with `draft.unavailable`.

| Event | Level | Fields | When |
|---|---|---|---|
| `draft.availability` | info, notice when not available | `available`, `reason` (when not available) | Whether the model can run: the first availability each AI draft use case reads, and each change after that. The app builds two use cases (the one that decides whether the AI draft is offered, and the AI screen's), so a launch can log the same availability twice, once from each. |
| `draft.unavailable` | notice | `reason` | A draft was asked for while the model cannot run. |
| `draft.rejected` | notice | `check` (`request`, `language` or `result`), `error`, `elapsed` (a result only) | The description broke a rule of the request, the device lacks the language data that grounding it needs (`draft.language` shows which), or the draft left after the checks broke a rule of the validation. |
| `draft.language` | info, notice when the data is missing | `supported`, `language` (when supported), `data` (`notNeeded`, `present` or `missing`) | The language of the description, and the device's language data that grounding it needs. |
| `draft.started` | info | `characters` | The model was asked. |
| `draft.retried` | notice | `stage` (`model` for the facts, `writing` for a section), `error` | A request of the model failed below the model (`serviceFailed`) and is tried once more ([ADR 0031](architecture/adr/0031-let-the-ai-draft-write-around-the-facts.md)). |
| `draft.written` | info | `summary`, `roles` (the jobs given duties), `technologies`, `softSkills` | What the requests of the sections wrote around the facts and their checks kept, before the final check reads it ([ADR 0031](architecture/adr/0031-let-the-ai-draft-write-around-the-facts.md), "A request per section"). |
| `draft.unwritten` | notice | `step` (`attribution`, `jobs`, `skills` or `summary`), `error` | A step after the facts failed or ran out of time: the draft keeps the facts and what the earlier requests wrote, and asks nothing more. |
| `draft.claims` | info, notice when one was withdrawn | `checked` (the personal items put to the check), `withdrawn`, `unchecked` (the check gave no answer, so every item is withdrawn and left blank) | The claim check judged the personal items ([ADR 0028](architecture/adr/0028-check-each-personal-claim-of-the-ai-draft-again.md)). |
| `draft.finished` | info | `elapsed` | The draft is ready. |
| `draft.refused` | notice | `elapsed` | The model's guardrails refused the description. |
| `draft.cancelled` | info | `stage`, `elapsed` | The person left, or asked again, while the draft was written. |
| `draft.failed` | error | `stage` (`model`, `grounding`, `claimCheck` or `result`; a first pass that runs out of time fails at `model` with `generationFailed`), `error`, `elapsed` | A step failed. |

### The correction (category `correction`)

A correction of a text the person wrote ([ADR 0047](architecture/adr/0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md)) ends with one of these lines, or with none when the person leaves first. The editor asks for them, with the page of the corrections (#993), only in a test build (a Debug build or a verified TestFlight install), until they are tried on a real iPhone.

| Event | Level | Fields | When |
|---|---|---|---|
| `correction.finished` | info | `outcome` (`proposal` or `unchanged`), `elapsed` | The model's text passed the check, or was the person's own. |
| `correction.stopped` | notice | `check` (`empty`, `number`, `name`, `limit`, `addedWord`, `otherWord`, `sign`, `lostWord`, `addedAtEnd`, `sentence` or `language`), `elapsed` | The check stopped the model's text, and the person's stays as written. `check` is the rule, never a word of the text. |
| `correction.dropped` | notice | `reason` (`unavailable`, `refused`, `failed`, `timedOut`, `tooLong` or `cutOff`), `elapsed` | There was no text to check. A text that is too long, or that looks cut off, is not sent, and its `elapsed` is 0. |

### The launch (category `launch`)

| Event | Level | Fields | When |
|---|---|---|---|
| `launch.previousEnded` | notice or info | `phase` (`foreground`, `launching` or `background`) | The first launch that reaches a ready composition tells how the run before it ended (ADR 0043 section 7). `foreground` or `launching` is a notice: the app closed by itself while in use, or before it was known to be away. `background` is info: the system's normal close, which the support file does not keep. After a normal quit nothing is logged. |

### The CV store (category `store`)

| Event | Level | Fields | When |
|---|---|---|---|
| `store.quarantined` | notice | `reason` (`noEnvelope`, `noDraftEnvelope`, `idMismatch`, `notACVFile`, `draft` or `invalid`) | The store found a CV file that does not read as one and set it aside in the quarantine. One line per file. |
| `store.quarantineFailed` | error | `reason`, as above | The store found such a file and could not set it aside, so it is left where it is and reported at every listing. The line is written once per file and run, not at every listing, so that one file cannot fill the record. |
| `store.writeRefused` | error | `reason` (`draft` or `invalid`: the reader refuses the file, as for `store.quarantined`; `notACVFile`; `tooLarge`: over the store's size cap; `differs`: it reads back as another CV; `noDates`: a CV never stored) | The store refused to write a CV because the file would not read back as that CV, and kept the version it had. The save rule refuses first everything the store cannot read, so this line is a defect of the app; the editor shows the save as `tooLarge`. |

The reason is the group of the damage, never the text of the check that found it, which can name a value of the file. The events name no file and no path.

### The editor (category `editor`)

| Event | Level | Fields | When |
|---|---|---|---|
| `editor.saveFailed` | error | `step` (`text`, `look` or `language`), `error` (`unavailable`, `conflict`, `deletedElsewhere`, `tooLarge`, `cvTooLarge`, `textTooLong`, `tooManyEntries`, `notEnoughContent`, `draftNotValid` or `other`) | A write of the open CV (its autosave, its look or its language) failed: the editor shows it as a status, and without this line nothing says the change was not stored. A write that is cancelled is no failure. |
| `editor.actionFailed` | error | `action` (`save`, `rename`, `duplicate` or `delete`), `error`, as above | A save, rename, copy or deletion the person asked for from the list or the editor failed. A load that fails logs nothing. |

### The trace store (category `trace`, TestFlight and Debug builds only)

| Event | Level | Fields | When |
|---|---|---|---|
| `trace.writeFailed` | error | `error` (`write`) | A run or the session's events could not be written to the device. The draft or the import goes on. |
| `trace.readFailed` | error | `error` (`corruptRun` or `write`) | A stored run or the session's events did not read back, or the folder could not be listed; the run is left out of the list. |
| `trace.shareFailed` | error | `error` (`share`) | The copies of a run to share could not be made or removed. |

### The support record (category `record`)

| Event | Level | Fields | When |
|---|---|---|---|
| `record.writeFailed` | error | `error` (`write`) | The support record could not be written to the device, or could not be emptied. The entries wait in memory and are written with the next one. |
| `record.readFailed` | error | `error` (`unreadable` or `write`) | The support record did not read back: `unreadable` when the file is too large or is no record, which the next entry replaces; `write` when the device could not read it now, which is left as it is. |
| `record.markerFailed` | error | `error` (`write` or `read`) | The run marker (ADR 0043 section 7) could not be written, which is tried again at the next change of phase; or the earlier marker was refused when read (`read`, logged once per process: before the first unlock it is expected, and a refusal that lasts keeps the marker closed), which is read again before each write. |

These three lines go to the unified log only, never into the record, so that a failing record does not fill itself: the `record.*` events are not in the support file. The record's store logs a failure that goes on once, and again when it comes back after a success; the run marker logs every failed write, which can only happen at a change of phase.

### The designs (category `designs`)

The app opens before the designs that ship with it are checked (#566). Once it is open, a check in the background brings them into the design store, the default design first, and renders a design only when it is new or changed: the first launch renders every bundled design, a launch after it renders none. The designs the store already holds are offered at once; a bundled design joins the picker and the export once it passes. The launch never waits for the check and never fails because of it.

| Event | Level | Fields | When |
|---|---|---|---|
| `designs.synced` | info, notice when a design was left out | `installed`, `upgraded`, `unchanged`, `adopted`, `repaired` (a bundled design the store listed but could not read, written again), `rejected` (the package was not valid), `notRendered` (the test render failed), `failed` (the store could not save it), `conflicts` (a design the app did not install holds its id), `elapsed` | The check brought the bundled designs into the store. A design left out is not offered; PDFs can still be made while the store gives the default design. |
| `designs.syncFailed` | notice | `reason` (`bundledDesignsUnavailable` or `designStoreUnavailable`), `elapsed` | The bundled designs or the store could not be read, so nothing was synced; the app goes on with the designs installed before, and PDFs can be made if the default design is among them. |
| `designs.interrupted` | info | `elapsed` | The check was cancelled during the sync or while the store was read. The designs saved before it stay saved, so the next launch offers them at once and does not render them again. |
| `designs.unreadable` | notice | `leftOut` (the designs the store lists but cannot read), `elapsed` | Installed designs the store could not read are not offered; the check writes a bundled one again (`repaired` in `designs.synced`), and the app goes on with the others. |
| `designs.unavailable` | error | `failure` (`bundledDesignsUnavailable` or `designStoreUnavailable`), `elapsed` | Once the check is over, the store gives no default design, so no PDF can be made: the export says so and offers "Try again", which checks the designs again. Writing goes on. |

### The share of an export (category `export`)

The export sheet writes the PDF to a file of its own for the system's share sheet, and removes it when the share sheet closes. When the app starts, it removes what an earlier launch left. Contact support writes its copies of the support file, which a mail attaches or the share sheet sends, through the same adapter in a folder of their own (#621), so a copy that cannot be written or removed is logged with these events too.

| Event | Level | Fields | When |
|---|---|---|---|
| `export.share.notWritten` | error | `error` (`notAName`, `noSpace`, `noPermission`, `readOnly`, `notFound` or `other`) | The file of a share could not be written, so the share sheet does not open. |
| `export.share.notRemoved` | error | `of` (`share` or `leftover`), `error` | The folder of a share, or one an earlier launch left, could not be removed; the next launch tries again. |

The `export.share.*` events name no path and no file name: the file's name holds the person's name.

The PDF itself is written where the app calls the exporter, so the exporter package, which stays free of the app's logger, logs nothing of its own. Both events are notices: a PDF that is wrong, cut or never made is what a mail to support is about.

| Event | Level | Fields | When |
|---|---|---|---|
| `export.finished` | notice | `pages`, `required` (the pages the CV needs, more than `pages` when the PDF is cut), `elapsed` | A PDF was made. |
| `export.failed` | error | `error` (`unsupportedLanguage`, `notReady`, `invalidDocument`, `incomplete`, `textNotVisible`, `renderingFailed`, `designsUnavailable` or `other`), `elapsed` | No PDF was made. A cancelled export is neither. |

### The released app's leftovers (category `legacy`)

After an import that left nothing out, the launch removes the released app's design files, their cache and its export settings, which hold nothing the person wrote.

| Event | Level | Fields | When |
|---|---|---|---|
| `legacy.leftovers.notRemoved` | error | `of` (`templates`, `templateCache` or `exportPreferences`), `error` | A file the released app left, with nothing the person wrote in it, could not be removed after the import; the next launch tries again. |

The event names a kind of file and a code, never a path.

### The coach (category `coach`)

The coach keeps a session closed halfway in a file of its own on the device, and reads the trades' forms from the app's bundle (#874).

| Event | Level | Fields | When |
|---|---|---|---|
| `coach.session.quarantined` | notice | `reason` (`noEnvelope`: not JSON with a version; `notACoachFile`: not a session's keys or types; `invalid`: a value out of its limits) | The session file could not be read as a session, and was moved to `Coach/Quarantine/`; the coach starts afresh. |
| `coach.session.quarantineFailed` | error | `reason`, as above | The session file could not be read as a session, nor moved aside; it stays where it is. |
| `coach.session.writeRefused` | error | `reason`, as above, or `tooLarge` (over the cap) or `differs` (read back as another session) | A session was not saved, as what would be written does not read back the same. |
| `coach.session.notWritten` | error | `of` (`save`, `remove`, `erase` or `purge`) | The session file could not be written or removed; with `erase`, an entry of the coach's folder could not be removed or listed by Erase everything, and stays named in its report; with `purge`, a copy in the quarantine could not be removed, or the quarantine listed, and stays. |
| `coach.session.quarantinePurged` | notice | `copies` (count) | Copies of damaged session files were removed from `Coach/Quarantine/`: kept longer than the retention, or beyond the most it keeps. |
| `coach.session.folderRefused` | error | `of` (`load`, `save` or `remove`) | The coach's folder is a link or not a folder: the store does not go through it, and the session reads as unreadable until Erase everything removes it. |
| `coach.session.tradeMissing` | notice | none | The session's trade is no longer in the app's bundle: it resumes as "my trade is not listed", with the answers its questions still take. |
| `coach.session.formUnreadable` | error | none | The form of the session's trade is in the app's bundle and does not read: the session is not resumed, and its file is left as it is. |
| `coach.forms.unreadable` | error | `forms` (count) | Listing a market's trades, the app's bundle held forms that do not read; they are left out of the list. |
| `coach.profile.textsUnreadable` | error | none | The fixed texts of a composed profile are in the app's bundle and do not read, or their folder is missing: the profile is composed with none. |
| `coach.banks.unreadable` | error | `files` (count) | Reading a market's trades for the coach's search, the app's bundle held files of the phrase bank that cannot be used, or lacks their folder (counted once); the search goes on with the others, or with none. |
| `coach.bank.trust` | notice; info for `siteUnreachable` | `fault` (`stateUnreadable`, `stateRefused`, `floorDamaged`, `stateNotSaved`, `floorNotSaved`, `siteUnreachable`, `rootMessageRefused`, `manifestMissing`, `manifestRefused`), and `check` for a message refused (`tooLarge`, `chainTooLong`, `syntax`, `unknownKey`, `repeatedKey`, `field`, `signature`, `epoch`, `belowFloor`, `generation`, `incomplete`) | Something was refused, missing or not kept while the device worked out which signed list of the phrase bank it may use (ADR 0048), at a reading or a refresh. It never widens what the device trusts. |
| `coach.bank.noTrust` | error | `reason` (`bundle`, with a `check` as above or `unreadable`; `floorUnreadable`; `laterGeneration`; `other`, with the error's type) | The device has no list it can trust now: the coach has no ready line, and nothing was asked of the site. |
| `coach.bank.file` | info for `kept`, `waiting` and `unreachable`; notice for the others | `market`, `part`, `outcome` (`kept`, `waiting` for a newer build, `setAside`, `missing` on the site, `unreachable`, `notReceived`: bytes that are not the signed ones, `notSaved`), and `check` for one set aside (`unreadable`, `otherEntry`) | A refresh asked for a file of the phrase bank, or set aside one it had. |
| `coach.bank.passedOver` | notice | `market`, `part`, `check` (`notReceived`, `unreadable`, `otherEntry`) | Reading the lines, a file on the device was refused; its market and part use the next file of the list, or have no line. |
| `coach.bank.store` | notice | `fault` (`recordUnreadable`, `recordNotSaved`, `filesNotRemoved`) | A refresh could not read or write its times, or remove files that no longer serve; the next one tries again. |
| `coach.bank.refreshed` | info | `checked` (flag: the site was asked for its messages), `hasList` (flag), `kept` (count) | A refresh of the phrase bank at a start of the coach ended. One that was cancelled logs nothing. |
| `coach.bank.notErased` | error | `of` (`files` or `record`) | Erase everything could not remove the downloaded files of the phrase bank, or the times of its refreshes. |
| `coach.record.unread` | error | `reason` (`newer`, `damaged`, `unreadable`, or `notListed`: the records' folder could not be listed) | What a CV made with the coach keeps beside it (#720) does not read: it counts as none, and the CV's page asks again. |
| `coach.record.notWritten` | error | `of` (`save`, `change` or `remove`) | The record of a CV could not be written, changed or removed; the CV is whole all the same. |

The events carry a reason, a kind of step, a count, or a market and a part of the phrase bank: never an answer, a trade, a path, an address or a hash.

### The tips (category `tips`)

At launch the app listens to the store's tip transactions and finishes each one it reads, verified or not, and grants nothing ([ADR 0040](architecture/adr/0040-sell-tips-through-the-app-store-only.md)). A tip bought from the tip jar is finished the same way, as soon as the store answers.

| Event | Level | Fields | When |
|---|---|---|---|
| `tips.unfinished.finished` | info | `count` (the transactions finished), `unverified` (how many of them the store did not verify) | Once per launch, after the transactions the store still held from an earlier run have all been finished. A count of zero is logged too. |
| `tips.update.finished` | info | `verified` (flag) | A transaction that arrived while the app ran was finished. |
| `tips.purchase.ended` | info, notice unless `completed`, `cancelled` or `windowClosed` | `outcome` (`completed`, `unverified`, `cancelled`, `windowClosed`, `pending`, `notAllowed`, `unreachable` or `failed`) | A purchase from the tip jar ended. A tip the store sold is finished first, the unverified one too, which grants nothing. `windowClosed`: the window of the tap closed before the store's sheet opened, so no purchase started. |

The events carry counts, flags and outcome codes only: no product, price, identifier or account.

The listener starts before the launch's trace exists, so an event it logs before then goes to the unified log only. From the moment a launch has made its trace, its events go through that trace's logger, so in a TestFlight or Debug build they also appear in `session-events.json`; a later launch's trace takes over from the earlier one.

## The trace of a test build

A TestFlight or Debug build also keeps a **trace**: each step of every AI draft and every import of pasted text, with the text it read and wrote ([ADR 0032](architecture/adr/0032-record-each-step-of-the-ai-draft-and-the-import-in-test-builds.md)). It is not this log: it lives in its own package, `DiagnosticTrace`, and never goes to the unified log.

- **When it is on:** in a Debug build, and in a Release build installed from TestFlight, which the app checks once per launch with `AppTransaction`. An App Store install, an unverified record, an offline first launch and an unknown answer all leave it off; the app then writes no file and makes no folder. A Debug build takes `-diagnosticsDistribution sandbox|production|unknown` to run the Release check with one answer.
- **What a run holds:** the input, then steps named from a closed set (`input`, `availability`, `languageData`, `request`, `response`, `check`, `removal`, `timing`, `finalDraft`, `event`, `failure`, `truncated`). Every entry of this log written while a run of its kind is open (`draft` for the AI draft, `import` for the import) appears in it as an `event` step, with the same line; the others go to the session's events.
- **What an AI draft's run holds, in order:** `input` (the description), `availability` and `languageData`; the `request` and `response` of the first pass (`call=draft`) and a `response` with `stage=model`, the draft it wrote; a `removal` with `stage=grounding`, what the rules took out of those facts; for each request of a section ([ADR 0031](architecture/adr/0031-let-the-ai-draft-write-around-the-facts.md)) a `request` and a `response` named by `call` (`job`, with its `role`, `jobRepair`, `tools`, `softSkills`, `moreSkills`, `summarySentence`, `summarySentenceRepair`), whose answer is the raw one, or `answered=false` with the error when there was none; a `response` with `stage=writing`, the summary, the duties of each job and the skills their checks kept (`wrote=false` when there was nothing to write around); a second `removal` with `stage=grounding`, what the final grounding changed or added to the facts with that writing around them; the `check` and the `removal` of the claim check; the `removal` of the result; `timing`, where `grounding` is the sum of both runs; and `finalDraft`. A draft that stops adds a `failure` and its `timing`. The log of the same draft carries none of the text.
- **Where it is:** `Library/Application Support/Diagnostics/` in the app's container: per run `run-<time>-<kind>-<id>.json` and the same name in `.txt`, a summary a person can read; and `session-events.json`. The ten newest runs and the last 200 session events are kept. The folder is excluded from backup (set again, and checked, at every launch before a file is written, so a folder an earlier launch left is covered; a failure writes nothing) and deleted with the app. A launch whose gate stays closed (an App Store build over a TestFlight install, or an answer that did not arrive) deletes the folder and the share copies. The share copies (`Share/`) hold the run's JSON and summary and the session events, with complete protection; the ones a launch finds are removed, and a copy that fails to write is removed with the rest.
- **Reading it:** the "Share diagnostics" button at the top of the CV list, shown only while the trace is on, lists the runs and previews the summary; its share button hands the two files of a run to the system share sheet, for example to AirDrop them to a Mac. Nothing leaves the device otherwise. On a simulator, the files are in the app's data container (`xcrun simctl get_app_container booted com.PigLardLord.prestocv data`).
- **Adding a step:** a type that traces takes an `any DiagnosticTracer` in its initialiser, with no default value (R17), and records with a step name and fields: `.text`, `.count`, `.flag`, `.duration` and `.token`. A test passes a `RecordingTracer`, from `DiagnosticTraceTestSupport`, and a preview a `NoTracer`.

## The support record

Every build also keeps a **support record** ([ADR 0043](architecture/adr/0043-keep-a-bounded-record-of-the-log-for-support.md)): the entries of this log at `notice` and above, from which Contact support makes a short file the person can read, clear, and choose to send. It is not the trace: it keeps the typed fields of the entries, never a text, and it lives in its own targets, `DiagnosticEvents` and `DiagnosticEventsFiles`.

- **What it keeps:** for each entry its level, category, event and fields, without the identifiers. Its time is kept to the minute. An entry equal to an earlier one but for its durations is counted on that one, which moves last and keeps the later fields ("3 times since …"). The 100 newest events of the last 14 days are kept. Older events are erased from the file when it is read or added to, not only hidden; if that cannot be written, Contact support shows the record as unreadable, with Clear.
- **Where it is:** `Library/Application Support/PrestoCVNext/Support/record.json` in the app's container. The folder is excluded from backup (set, and checked, before the first write of each launch) and has complete protection on iOS; it is deleted with the app. "Clear the record" on the Contact support screen removes the whole folder, a temporary file of an interrupted write included.
- **What the file shows:** the app's version and build, the system and its version, and the device's family, never its model; then the events, newest first, with their times in UTC.

## Adding a line

1. **Declare the category once**, in the module that owns the flow, if it has none: `extension LogCategory { static let export = LogCategory("export") }`. A module that is a step of the same flow, as the PDF reader is of the import, logs under the category of the module it serves (`public` there) and declares none; a source check fails when two files declare one name.
2. **Take the logger in the initialiser**, as `any DiagnosticLogger`, with no default value (R17). The composition root passes the one it made (R4); a test passes a `RecordingLogger`, and a preview a `SilentLogger`.
3. **Write the event with a shorthand**, and fields of the kinds above: a case name becomes a `token` through a `switch` that spells it out, and an error conforms to `LoggableError`.
4. **Test it** with `RecordingLogger` and `TickingClock`, from `DiagnosticLoggingTestSupport`: the event, its level and its fields; and, once per module, that a word put in the CV appears in no line.
5. **Add the event to the tables above.**
