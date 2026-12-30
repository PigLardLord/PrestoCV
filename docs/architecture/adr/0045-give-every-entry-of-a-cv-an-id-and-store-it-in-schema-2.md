# 0045. Give every entry of a CV an id, and store it in schema 2

- **Status:** Accepted; amended 2026-12-19, 2026-12-20 and 2026-12-28
- **Date:** 2026-12-18
- **Amended:** 2026-12-19: a CV keeps projects, stored under an optional `projects` key of schema 2, with no new schema version (#851) (Decision, "Projects in schema 2"); 2026-12-20: the draft block's version 2 keeps the coach's proposed lines and the records of the confirmed ones (#871) (Decision, "The draft block, version 2"); 2026-12-28: a handled line is offered again, unticked, where the person picks from the bank's lines, and the editor's copy says how the lines stand (#720; the stored form does not change); 2026-12-29: the draft block's version 3 has the origin of a composed profile (#993) (Decision, "The draft block, version 3"), and its version 4 what the person decided on the corrections of their own texts (#993) (Decision, "The draft block, version 4")
- **Related:** issue #535 (this decision), #522 (the draft block), #507 (the coach, which needs it); [ADR 0009](0009-persisted-schema-v1.md) (amended by this one), [ADR 0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md); [R2](../rules.md#r2-pure-layers-read-no-ambient-state), [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema)

## Context

In this record, an **entry** is one item of a section of a CV: a job, a study, a skill, a language, a certification or a profile. An interest is not an entry here: it is a single text.

- **The draft marks values by their place.** Since #522, a CV keeps a draft block beside its values: which values the import wrote and the person has not changed. A mark names its value by the field and the position of the entry in its section ("the role of job 0").
- **Entries have no identity.** When the person edits the entries, the CV cannot tell which old entry each new one is. ADR 0009 chose the safe answer: a mark stays only on an entry whose values are all unchanged. So if the person corrects the role of an imported job, the job loses the marks of its company, its place and its dates too, although those are still the imported values (#535).
- **The coach needs more.** The next pieces of the coach (#507) keep proposals and notes under a job. They must stay with that job while the person edits it, moves it or adds others around it. That needs an identity that lasts.
- **Files are already out there.** Versions 1.1 and 1.1.1 store CVs in schema 1 (ADR 0009), without ids. Every such file must still open, with every value as it was.
- **No `UUID()` in the domain.** The domain cannot make random values (R2), so an id cannot be a fresh UUID made where the entry is made.

## Decision

### The id

- **Every entry of a CV has an id (`EntryID`):** a whole number from 1 to 2³¹−1, unique among the entries of that CV. It means nothing outside its CV, and it is never printed. Interests have none: the list never holds two equal texts, so an interest's text already tells it apart.
- **The CV gives the ids.** When the CV is made or its sections change (`CV.setSections`), an entry keeps its id. An entry with no id (a new one) gets a new number. If two entries have the same id (a copy), the first keeps it, with its marks, and the other gets a new number: both hold the same values then, so a mark stays true whichever keeps it.
- **A new number is one that no entry of the CV had before the change:** one above the highest id of the old and the new entries or, once that highest is 2³¹−1, the lowest number none of them has. So an entry deleted in the same edit never gives its id to a new one. The number is not stored apart: after a save, an id can come back only once every mark under it is gone with its entry.
- **The editor keeps the ids of its rows.** Each row of the form carries the id of the entry it shows; the view never sees it. A new row, or a row that arrives as a copy of another, gets its id from a counter of the editor. That counter has seen every id the editor met, and gives a number above all of them (or, past 2³¹−1, the lowest it has not seen). So a new row keeps the same id through every autosave, whatever happens to the rows around it. The id of a row the person removed is never given again in that editor.

### What the draft does with it

- **A mark names its entry by id:** "the role of the entry 7". A mark on an interest names the interest's text.
- **A mark stays while its value stays.** When the sections change, a mark stays if the entry with its id is still there and the marked value is unchanged; an interest's mark stays while its text is in the list, even on another row of the list or after the person removed the text and typed it again before a save, since the text is still the imported one. So:
  - an edit of one value removes only that value's mark: the other values of the entry keep theirs (#535);
  - a move keeps every mark; a deleted entry takes its marks with it;
  - a row the CV cannot hold yet (a profile whose link cannot be read, a language with no level) is left out of the CV, so its entry takes its marks with it, as a deleted one does; once the row can be read again, its entry comes back with its id and without those marks. Keeping them would need the editor to follow the marks row by row, not through the CV; this is left for later;
  - a new entry and a copy have new ids, so no mark lands on them, even when their values equal those of an entry that had marks.
- **Marks only go away after the import** (ADR 0009, unchanged): when an editor's text is written onto the stored CV, a mark stays only if both keep it. The editor keeps only the marks its form has kept since it opened the CV (`EditorViewModel.formShown(on:)`), and so does a copy it saves after a conflict. So a value the person changed and then typed back as it was does not get its mark back, whether a save came between or not.

### The file: schema 2

- **The app writes schema 2.** It is schema 1 with two changes:
  - each entry of a section has an `id` key beside its values: `{"id":7,"role":"Engineer",…}`;
  - a mark of the draft names an entry by its id (`"entry":7`), and an interest by its position in the list (`"index":2`). A detail of the person has neither, as before.
- **The rest is unchanged:** the same keys, the same value forms, the same caps, and the same reason when a value is wrong. The draft block keeps its own `version`, 1 (2 since #871, below).
- **Strict, as ADR 0009 asks.** In a schema-2 file, an id that is missing or not a whole number makes the file "not a CV file". An id outside 1 to 2³¹−1 is corrupt ("entry id"). Two entries of the CV with the same id are corrupt ("entry id taken"). A mark that names an id the CV does not have, an id in another section, both an id and a position, or neither where one is due is corrupt ("draft place"). Each such file goes to the quarantine, as today.

### Files of the versions already released

- **A schema-1 file is read, never rewritten on read.** Reading it gives its entries the ids 1, 2, 3… in a fixed order: the sections in the order experiences, education, skills, languages, certifications, profiles, and each section in its own order. Each mark moves from its position to the id of the entry at that position; an interest's mark moves to the interest's text. Every value stays as it was.
- **Two reads of the same file give the same ids.** So the editor's copy and the stored CV always agree on every entry, which the merge of their marks needs.
- **The file becomes schema 2 at its next save,** through the usual write, which reads back what it wrote (ADR 0009). Until then the file stays as 1.1 or 1.1.1 left it, byte for byte.
- **A damaged schema-1 file fails as it did:** the same outcome and the same reason, its checks in the same order (a mark at a position outside its section is found after the rest of the draft block).
- **The legacy store of 1.0 and 1.0.1** is imported as before (`ImportLegacyStore`, ADR 0009). The CV it makes is numbered as above and stored in schema 2. The ids the legacy files gave their entries are not used.
- **The samples the app ships, and the files the UI tests seed, stay in schema 1.** They are read through the same path as a released file.

### What an older app does with a new file

- **1.1 and 1.1.1 do not open a schema-2 file.** They read the top-level `schemaVersion` first (the frozen envelope of ADR 0009). They see 2, a version newer than theirs, report the CV as needing an update (`upgradeRequired`), and leave the file as it is: no write, no quarantine, no deletion. Checked by running the reader of 1.1.1 on a file written by this change.
- **1.0 and 1.0.1** never read the store of schema 1 or 2.
- **Going back is not supported.** After a person updates, saves a CV, and then installs an older version again, that CV stays unreadable until they update again. Nothing is lost.

### Projects in schema 2 (amended 2026-12-19, #851)

- **A CV keeps projects.** A project is something the person built and can show: an app, a site, an open-source project. It has a name, a link, a period, a description and the technologies it was built with. The technologies follow the list rule of the interests: one line each, trimmed, none empty, no two equal ignoring case.
- **A project is an entry.** It gets its id from the same numbering as every other entry. Projects are numbered last, after the profiles, so a CV without projects keeps the ids it had.
- **No screen shows a project yet, and no design prints one** (#819 adds them). Until then:
  - the editor keeps the projects of the CV it stands on, with their ids, through every write and copy: no row of the form, new or taken from another editor, keeps a project's id;
  - the export leaves the projects out;
  - no mark of the draft can name a project, and the import makes none;
  - a project over a limit makes the CV `cvTooLarge`, naming no field.
- **In the file, `projects` is an optional key of schema 2.** It is absent when the CV has no projects, as the draft block joined schema 1 (#522), so a CV without projects is written byte for byte as before. An empty list is corrupt ("projects empty"), and a null is not a CV file, so each CV has one stored form.
- **A project is read as strictly as any other entry:**
  - its stored form is `{"id":…,"name":…,"link":…,"description":…,"start":…,"end":…,"current":…,"technologies":[…]}`;
  - only `link`, `start` and `end` may be absent;
  - a link not in its canonical form is corrupt ("project link");
  - a period the one rule refuses is corrupt ("project period: …");
  - a list of technologies not already in the form of the list rule is corrupt ("project technologies");
  - the caps of every text and list apply ("size limits").
- **A schema-2 file without the key opens, with no projects.** It is never rewritten on read; its next save writes it as before, since it holds no project.
- **Why no schema 3.** Schema 2 has reached only the test builds, from PR 815 on; no App Store version writes it. A new version would buy nothing for the released apps: 1.1 and 1.1.1 already stop at schema 2. It would cost a third reader. It would also make every test build stop on files of this one. Requiring the key would send every schema-2 file the test builds wrote to the quarantine.
- **The accepted cost.** A test build from before this change reads past the `projects` key. If it then saves a CV that has projects, it does not write them again, and they are lost. The risk is small:
  - going back is not supported (above);
  - no screen can make a project until #819;
  - those builds are internal and short-lived.
- **A key the reader does not know** is read past and not written again, at the top of the file and inside an entry, as before. ADR 0009's strict decoding requires the known keys; it does not refuse unknown ones. A test pins this.
- **Checks:**
  - a CV with projects keeps every value and id through a save, an open and the next save;
  - a file of 1.1 and 1.1.1 opens with no projects and is saved in schema 2 without the key;
  - the CV the test builds wrote in schema 2 is kept as a fixture, byte for byte: it opens with every value, id and mark, and a CV without projects is still written exactly so;
  - every damaged project is corrupt, with its reason;
  - the walks over the sections, each pinned by a test: the numbering, the save rule, the copy, the draft, the editor, the export and the import.

### The draft block, version 2 (amended 2026-12-20, #871)

- **The draft keeps the coach's lines** (ADR 0036). Version 2 of the draft block adds three lists beside the marks and the texts not placed:
  - `proposals`: the lines the coach proposes, open or removed. Each has its line id, its source, the SHA-256 of its form (the proposed ADR 0046, section 7), its place (`summary`, `skills`, or `experiences` with the job's `entry`), its pieces, its label (`answers`, `trade`) and its state (`open`, `removed`);
  - `records`: the lines the person confirmed, each with the values of its proposal but the state, and the exact `text` written into the content;
  - `handled`: the ids of the lines the coach never proposes again by itself for this CV (the page of the ready lines offers them unticked, #720): a confirmed line the person then edited, a skill given a level included, or deleted (its record goes), and a line the person already had at its place when confirming it, which writes nothing and leaves no record, so taking a confirmation back never removes the person's own line;
  - a piece is `{"text":…}`, or a slot `{"slot":…}`, with `one` and `other` for a number, and an `answer` once the person gave one. A slot without an answer is a gap: stored, never printed;
  - a mark's origin is `{"kind":"imported"}`, `{"kind":"answered"}`, or `{"kind":"trade","line":…,"source":…}`. Nothing writes `answered` or `trade` yet: they are reserved for the coach's integration (story A6 of #507), which marks the values it writes from the person's answers and from a trade's lines, so that it needs no new draft version.
- **Strict, as ADR 0009 asks.** The three lists are required in version 2: missing or null is "not a CV file". Then:
  - a value its value object refuses (a line id or a source that is not one line, a hash that is not 64 lowercase hexadecimal digits, an unknown label or state, a piece of no known shape) is "draft proposal";
  - a place the CV does not have, or an entry where none is due or missing where one is, is "draft place";
  - a handled id that is not one line is "draft handled line";
  - a line held twice, among the proposals, the records and the handled lines, is "draft duplicate line";
  - a record whose line has a gap, whose text is not one line or is blank, or whose text the content does not hold at its place, is "draft record". The stored text is what was written: it is never compared with what the line would print today, so a later change of that rule leaves every stored record as it is;
  - an unknown origin, or an origin with values it does not take, is "draft origin"; the caps apply ("size limits").
- **One list of the draft's sizes.** The texts and lists the draft stores are listed once, in the domain (`DraftBlock.storedTexts`, `storedCounts`). The save rule counts them in the limits of one text, of one section and of the whole CV (`CVLimits`), and the reader caps the same list ("size limits"), whose text cap is the save rule's own number and whose list cap is above it. So every draft the save rule takes reads back, and a CV is never saved only to be quarantined.
- **One check of the draft.** The reader's check of a draft (`DraftBlock.check`: each entry it names is in the CV, each line once among the proposals, the records and the handled lines, each record's line in the content) is the save rule's too: a draft that fails it is `SaveVerdict.draftNotValid(reason)`, and nothing is written. No operation of the domain builds such a draft: confirm, unconfirm, fill, remove, restore and the person's edits are checked by a seeded property test that saves and reads back after every step. The store's own read-back before a write stays as the last guard, and logs a refusal (`store.writeRefused`) with its reason.
- **A proposal under a job the CV does not have is refused, not dropped.** The domain drops a job's proposals with the job, as it drops its marks, so this app never writes one. A file that holds one is damaged; the quarantine keeps the rule of ADR 0009, never a silent repair.
- **Version 1 is still read.** A draft of version 1 (1.1, 1.1.1, and the test builds before this change) opens with every mark and text. It knows only the import's origin, and reads past keys named like the new lists, as the reader of 1.1.1 does. The next save writes version 2. A schema-1 file holds a draft of version 1 only.
- **A newer version is left alone.** A draft of a version above the one the build knows in schema 2, or of version 2 in schema 1, is `upgradeRequired`: never decoded, written or quarantined. The test builds before this change meet a draft of version 2 in the same way.
- **Checks:**
  - a CV with proposals, records, handled lines and both new origins keeps them through a save, an open and the next save;
  - a draft over a limit is refused at save, and a draft at the limits the save rule takes reads back;
  - a draft the reader's check refuses is refused at save, with the check's reason, and random sequences of the coach's operations and the person's edits save a draft that reads back after every step;
  - the written form is pinned byte for byte;
  - every damaged value is corrupt, with its reason;
  - both released forms of version 1 open and are written back as version 2, their marks and texts unchanged;
  - a draft of an unknown version is left untouched.

### The draft block, version 3 (amended 2026-12-29, #993)

- **A composed profile has an origin of its own** (the composed profile, #993): `{"kind":"composed"}`, with no other value, on `personal.summary` alone. It says the app joined the person's lines, answers and text, and the person used the result and has not changed it since. An edit drops the mark, as it drops any other.
- **A confirmed line may stand as a sentence.** The lines ticked in a used profile keep their records, so that the person can untick one and only its sentence leaves the profile. Such a record's text is not a line of the summary: it stands there as a whole sentence, with the full stop it got if it had none. It stays so while the person changes the rest of the profile; a line whose own words change is theirs, and is handled.
- **Nothing else changes.** Version 3 has the lists and the other checks of version 2. The composed mark on another field, with a value beside it, or in a draft of version 1 or 2, is "draft origin". A record that stands only as a sentence in a draft of version 2 is "draft record", as in the builds that wrote that version.
- **Version 3 is written only where it is needed:** the draft has the composed mark, or a record that stands as a sentence. Every other draft is written in version 2, byte for byte as before, and a CV goes back to version 2 when it has neither any more. So a build that knows version 2 at most opens every CV without a composed profile, and leaves the others alone (`upgradeRequired`); in version 2 it would take a record that stands as a sentence for a damaged file. Versions 1 and 2 are still read.
- **Checks:** a kept file with a draft of version 2 opens with every mark, proposal and record, and is written as the same bytes; the mark and a record that stands as a sentence are saved and read back; the damaged forms above are corrupt; and the random sequences of the draft's operations use a composed profile and undo it.

### The draft block, version 4 (amended 2026-12-29, #993)

- **`decisions`** lists what the person decided on their own texts ([ADR 0047](0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md)), one line of the summary or of a description each: the `field` and `entry` of the text as a mark names them, its `line` there, counted from 0, the text as it was `written`, the `proposal` when a correction was decided on, the `text` now in the CV, and `endMeant`, true when a sentence that seemed cut off was left as it is. The kind follows from them: the text is the proposal (used), the one written (kept), or another (used after an edit).
- **The text as written stays in the file,** so that the page can show it and bring it back at any later visit.
- **A decision lives as long as its text.** The content holds `text` on its `line` at the place, without the mark of a list, or with it when the person typed it as a part of the text ("3. Platz"), and never the line of a record, so of two equal lines each has its own decision, or none. An edit of the other lines moves the decision with its line; when more than one line could be it after the edit, the decision goes. When the person changes or removes that line, the decision goes with it, and the new text can be proposed for correction. Using a composed profile takes the decisions on the summary away, and its undo brings them back.
- **A corrected text has an origin of its own:** `{"kind":"corrected"}`, with no other value, on `personal.summary` or a description. An edit of the value drops the mark, as it drops any other.
- **Damaged forms:** a decision whose text the content does not hold on that line, two on one line, that names a field of another kind, whose texts are not one trimmed line each, whose proposal is the text written, or that decides nothing is "draft decision"; the corrected mark elsewhere, with a value beside it or before version 4 is "draft origin". The list is required in version 4, never null, and counts in the size limits.
- **Version 4 is written only where it is needed:** the draft has a decision or the corrected mark. Every other draft is written in version 3 or 2, byte for byte as before. A build that knows version 3 at most leaves a CV with decisions alone (`upgradeRequired`), and opens every other. Versions 1 to 3 are still read.
- **Checks:** kept files with a draft of version 2 and of version 3 open with every value and are written as the same bytes; decisions are saved and read back; the damaged forms are corrupt; and the random sequences of the draft's operations answer, edit and undo.

## Consequences

- **#535 is fixed:** editing one value of an imported entry keeps the marks of the others.
- **The coach can hang things on an entry.** A proposal or a note under a job names the job's id and stays with it through edits and moves (#507).
- **The code:**
  - in the domain, `EntryID` and the id of every entry, the numbering in `CV`, and the marks of `DraftBlock` by id;
  - in the store, `CVFileV2` is written and read; `CVFileV1` is read only, and its reading is the migration;
  - in the editor, the rows carry the ids of their entries, and `admit` gives the new ones;
  - the import marks its values by the ids of the entries it made.
- **Entries now differ by their id.** Two entries with the same values and different ids are not equal. A test that compares entries it built with entries a CV holds must give the ids, or compare the values.
- **Each edit of the sections looks up entries by id.** A CV holds at most a few hundred entries (`CVLimits`), so this costs nothing that matters.
- **Checks:** tests of the domain (numbering, copies, anchoring by id), of the store (both schemas, every damaged id, the files written by 1.1 and 1.1.1 kept as fixtures, the next save), of the legacy import, of the editor (new rows, copies, removed rows), and of the autosave.
- **A later change of the draft** (the coach's proposals) raises the draft's `version` inside schema 2, as ADR 0009 already says. It did: version 2 (#871, "The draft block, version 2") version 3 (#993, "The draft block, version 3") and version 4 (#993, "The draft block, version 4").

## Alternatives considered

- **Keep marking by position, and guess better.** Matching old and new entries by their values cannot tell an edited entry from a new one, so it can only drop marks, never keep the right ones (#535). Rejected.
- **A random id (UUID) for each entry.** It needs randomness where the entry is made, which the domain may not use (R2), and a generator passed through every place that makes an entry: the import, the editor, the samples, the tests. A number that the CV gives needs none of that, and is shorter in the file. Rejected.
- **Store the next number in the file.** It would make a deleted entry's id never come back across saves. But nothing keeps an id once its entry is deleted: its marks go with it. It would add a value that every write must keep right. Rejected for now; a later need can add it with a new schema.
- **Give interests ids too.** An interest is one text and the list has no two equal, so its text is its identity. Ids would change the shape of `interests` in the file for no gain. Rejected.
- **Rewrite every schema-1 file when the app starts.** A migration at start writes files the person did not change, and a failure halfway leaves a mixed store. Reading the old form and writing the new one at the next save gives the same result with no extra write. Rejected.
- **Keep schema 1 and add the ids as optional keys.** 1.1 and 1.1.1 drop keys they do not know when they save, so an older app would silently remove the ids and leave marks pointing at nothing. A new schema version makes the older app stop instead. Rejected.
