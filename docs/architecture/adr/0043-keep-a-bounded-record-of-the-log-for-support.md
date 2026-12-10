# 0043. Keep a bounded record of the log for support

- **Status:** Proposed
- **Date:** 2026-12-07
- **Related:** [ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md) (its §4: each backend is its own decision), [ADR 0032](0032-record-each-step-of-the-ai-draft-and-the-import-in-test-builds.md), [ADR 0008](0008-single-composition-root.md), [ADR 0026](0026-keep-the-core-portable-to-android.md), [R4](../rules.md#r4-one-composition-root), [R5](../rules.md#r5-views-render-view-models-present-neither-decides), [R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary), [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema), [R13](../rules.md#r13-localisation-happens-at-the-edges), [R18](../rules.md#r18-pure-targets-stay-portable-to-android), issue #621

## Context

- **A mail to support says little about what failed.** The person writes "the import does not work"; the app's version, the device and the error's code are what support needs first, and the person rarely knows them.
- **An App Store build keeps nothing about its errors.** Its log goes to the unified log only ([ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md)), which a person cannot read without a Mac. The trace keeps the steps of each draft and import, with the text read and written, so it is on in test builds only and must never be reused for this ([ADR 0032](0032-record-each-step-of-the-ai-draft-and-the-import-in-test-builds.md)).
- **The log's entries carry no CV content by construction.** The event is a `StaticString`, and the fields are a closed set of kinds: counts, durations, flags, tokens chosen in code, identifiers and errors by type and code (ADR 0030 §2). Kept as they are, they say what happened and nothing the person wrote.
- **ADR 0030 §4 left each later backend to a decision of its own**, and named a record of the last entries for a "Copy diagnostics" button as one.
- **The trace named the device wrongly on a Mac.** `TraceDevice` wrote "iOS" and the processor architecture, the same on every Mac.
- **The owner decided (issue #621, 2026-12-07):** a pushed Contact support screen shows the file, and the person chooses each time to write with it or without it; the record keeps 100 events or 14 days, with repeated events counted as one.

## Decision

### 1. A second backend of the log: the support record

- **Every build keeps a record of the entries at `notice` and above.** The composition root (R4) puts `MinimumLevelLogger(minimum: .notice, next: StoringLogger(store:now:))` beside the unified log in a `FanOutLogger`, and gives that chain to the trace as its log, so a test build's trace sees the same entries.
- **One record per process.** `TraceSettlement`, which the composition holds for the whole process, makes the store once, so a launch tried again writes into the same record.

### 2. What an event holds

- **The entry's level, category, event and fields, without its identifiers.** An identifier says nothing about the person, but the record does not need one, and it could tie one mail to another.
- **The minute of its first and of its last time, and how many times it came.** The file shows the times in UTC.
- **Words, never text.** The category, the event, a token, an error's type and its code are kept as a `RecordWord`: letters, digits, `_`, `.`, `<` and `>`, at most 128 of them; any other character becomes `_`. A type name with a space or a comma in it cannot bring text in.
- **A new field kind of ADR 0030 needs a decision here too.** `RecordedField` converts `LogField` in a switch with no default, so a new kind does not compile until it is placed.

### 3. Bounds

- **The 100 newest events, none whose last time is older than 14 days, and none dated more than a day ahead of now:** a clock set ahead would leave events that never age out. An event keeps at most 32 fields, the first ones: the file is read back with that bound. The bound holds in the file, not only on the screen: an entry drops the expired events before it is matched against them, so a repeat after the gap counts once; and a read that finds expired events replaces the file without them, or removes it when none are left. A read whose replacement cannot be written fails, so that the screen shows the record as unreadable, with Clear, and never as empty.
- **A flood evicts older events.** A loop that logs many distinct events pushes the older ones out of the 100, and the entries wait in a queue of 100 between two writes, so the count of a repeat past 100 between writes is undercounted. The record is not throttled: it is a record of what the person met, not an audit.
- **A repeated event is counted on the first.** An entry equal to a kept event but for its durations moves that event last, takes its later fields and counts one more, up to 999,999.

### 4. The store

- **`DiagnosticEvents` is pure and portable** (Linux, Android: R18): the port `EventStoring`, `StoringLogger`, `RecordedEvent`, `EventRetention`, `DeviceFacts` and `SupportReport`.
- **`DiagnosticEventsFiles` keeps the record in one JSON file,** `Support/record.json` under the app's folder, with Foundation and `Synchronization` (a `Mutex`) only, so it runs on Linux too. `record` never waits ([ADR 0030](0030-log-through-one-interface-that-carries-no-cv-content.md) §2): it queues the entry, at most 100 of them, and one actor writes. Each write is atomic, and Clear removes the whole folder, so that no temporary file of a write cut short outlives it (the next write makes the folder again and protects it); on iOS the file has complete protection. The folder is excluded from backup, and the exclusion is set and checked before the first write of each process.
- **The file is read strictly** (R8, R12): its schema version, at most 100 events, each field with the value of its kind, each word as above, the times in range and in order, at most 2 MB. A file that fails is unreadable: the screen shows the device's facts only, and the next entry replaces it. A file the device cannot read for now, while it is locked, is left as it is, and the entries wait.
- **The store's own failures go to the unified log only,** as `record.writeFailed` and `record.readFailed`, never into the record.

### 5. The support file

- **`SupportReport.text(facts:events:)` makes it:** `App: <version> (<build>)`, `System: <system> <version>`, `Device: <family>`, then the events, newest first: `<UTC minute> <level> <event> <key>=<value>… (<n> times since <UTC minute>)`.
- **The device is named by its family, never its model:** a model narrows down who wrote.
- **The file is in English,** for support; the screen around it is localised (R13).
- **`DeviceFacts` replaces `TraceDevice`:** the trace names the family's system (macOS on a Mac, iPadOS on an iPad) and the model.

### 6. The person decides

- **Contact support shows the file before anything leaves,** as selectable text, and **Clear the record** removes it. "Write without the file" opens a mail with no subject and no body.
- **With an account in Mail, "Write with the file attached"** opens the system's composer to the support address, with the subject `PrestoCV support (<version>, <build>)` in the app's language and the file attached as `PrestoCV-support.txt`, which the person can remove before they send: MessageUI's composer on iPhone and iPad, and on a Mac a new message of the mail app through the Compose Email service, which attaches a copy of the file. The screen asks the device each time it opens (`MailAvailability`, a port the app's platform layer implements).
- **Without one,** the screen says so and offers to copy the address and to share the file through the share sheet.
- **What leaves is the file as the screen shows it,** not a later read. Each mail or share writes a copy of it in a folder of its own under the temporary folder, which goes when the composer or the share sheet ends, and the next launch removes what is left. A copy that cannot be written opens nothing and the screen says so.
- **The screen tells how it ended:** "Your email is in the Mail outbox." only when MessageUI says the mail went there, and "The email could not be prepared." when it failed; a draft, a cancel and a Mac's hand-over to its mail app tell nothing.
- **Sending empties nothing.** The record keeps its events until they age out or the person clears it, so the screen says the file stays on the device for at most 14 days and leaves only when the person sends it.
- **Nothing is sent by the app.** The record leaves the device only in a mail the person writes and sends, or in a share the person makes.

### 7. The run marker: whether the last run closed by itself

- **One small file, `Run/phase`, holds the last phase of the run** as a word: `launching`, `foreground`, `background` or `ended`. It is not in the record's folder, so that Clear cannot remove the marker of a run in use. It holds a word and nothing else, is excluded from backup and, on iOS, closed only until the first unlock (the record's folder is `complete`: a change told while the device is locked, as a background launch can be, must not fail and leave a stale token), and is read strictly: any other text, or a file larger than 16 bytes, reads as no earlier run.
- **The decision, in order:**
  1. The app starts the marker in the step that starts the first launch, before the launch's first await: it reads the earlier token, then writes `launching`, or `background` only when the system says it is a prewarm (iOS: the environment variable `ActivePrewarm` is `1`; macOS: never). The app's state is no such signal: it is not yet active while its `App` is made, in a normal launch too. `ActivePrewarm` stays `1` for the whole process, so a crash between `App.init` and the first activation of a prewarmed launch reads `background`. An earlier token the device keeps closed (before the first unlock) is not "no file": nothing is written until it is read again (before each write), and the earlier run is told once, by the first change of phase after it can be read if a composition is ready, or when one becomes ready. A refused read is logged once per process as `record.markerFailed` (`read`), so a refusal that lasts is visible.
  2. The app's phase is observed once per process by the composition's holder, never by a window or a scene: `active` writes `foreground`, `background` writes `background` (iOS only), a Mac's quit writes `ended`. On a Mac, an app that is not frontmost is `inactive`: a Mac never closes the app quietly in the background (no sudden termination, and every quit posts `willTerminate`), so a crash while another app is in front is told, and a launch that settles before its first activation keeps `launching`. `inactive` (a call, the Control Centre, the app switcher on its way) is no phase and changes nothing.
  3. Every change goes through one lock in the order the app tells it, and is written before the call returns: the quit of a Mac ends the process right after it is told. **A bounded exception to R19:** the composition root reads, creates the folder, sets its attributes and writes the marker on the main thread (`CompositionHolder.start()` and the observer's block). The bound is one file of at most 16 bytes, written before the call returns, because a write left to a task would be lost at a Mac's quit. The architecture checker does not see it (R19 flags async functions, not synchronous file calls), so there is no `rules.json` entry. No task of its own exists for a change, so none can overtake another.
  4. A phase told is a fact and is written at once, also during the launch. When the launch settles, ready or failed, the app's real state is read and written, always, so a change that came before anything listened is not missed.
  5. `ended` absorbs: nothing told or read after it changes the token.
  6. A write that fails is logged as `record.markerFailed` to the unified log and tried again at the next change.
  7. The next launch decides by the token it reads, once per process, when its first ready composition logs `launch.previousEnded`: `foreground` or `launching` is a notice (the run ended unexpectedly while in use), `background` is info (the system's normal close), `ended` or no marker logs nothing.
- **The failure mode is visible, not hidden:** a token one change stale mislabels a phase at worst, and in use is always the last thing the app told. False positives are accepted, and the file says "unexpectedly", never "crash": a Mac force quit, a device that powers off in use, a kill while in use (which is a true one).
- **No text can reach the marker or the line:** the token is one of four words chosen in code, and the event holds the phase word only.

## Consequences

- **Support gets the version, the device and the recent error codes** with the first mail, and the person sees exactly what goes.
- **An App Store build keeps a file about its own errors.** The privacy page says so, with the support mail, which support keeps for 12 months. The answer in App Store Connect stays "Data Not Collected": the file goes only by the person's own act, each time.
- **Entries made while the device is locked and the file cannot be read wait in memory,** and are lost if the app ends first.
- **The checks:**
  - tests of the retention, of the file line by line, of the record's JSON form and of its strict reading;
  - tests of the screen's choices (with and without Mail, the composer's ends, the copy of the address), of the attachment and its copy through the composition, and UI tests with stand-ins of the composer and of the share sheet, as no test can drive the real composer;
  - a word put in an imported CV is absent from the file and from the record, through the real import and the composition;
  - a source check that the store's API takes no `String`;
  - the run marker: a table of the eight counterexamples of #674 on the ledger (Linux), the keeper over a real file (Linux), and the holder (Mac) with the app's phase scripted;
  - [modules.md](../modules.md) lists the two targets and their edges, and the architecture checker's `rules.json` gives them their rules.

## Alternatives considered

- **The trace in every build.** It holds the text the person typed ([ADR 0032](0032-record-each-step-of-the-ai-draft-and-the-import-in-test-builds.md)).
- **A record in memory only.** It is gone when the app ends, and a person often closes the app after a failure, before writing.
- **Reading the unified log back with `OSLogStore`.** On iOS it reads the current process only, so it loses the same entries, and it brings the system frameworks' lines, whose text the app does not control.
- **MetricKit.** It reports crashes and hangs a day later, not the app's error codes.
- **A crash-reporting service.** It sends data off the device without the person's act and changes the privacy answers; it would need its own decision.
- **50 events or 7 days.** The owner chose 100 events or 14 days.
