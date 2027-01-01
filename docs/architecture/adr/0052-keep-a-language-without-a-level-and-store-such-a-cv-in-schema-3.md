# 0052. Keep a language without a level, and store such a CV in schema 3

- **Status:** Proposed
- **Date:** 2027-01-01
- **Related:** issue #1043 (point 3); [ADR 0009](0009-persisted-schema-v1.md) and [ADR 0045](0045-give-every-entry-of-a-cv-an-id-and-store-it-in-schema-2.md) (the stored form, both extended by this one), [ADR 0007](0007-each-package-owns-its-model.md), [ADR 0011](0011-typed-html-builder.md), [ADR 0027](0027-import-a-cv-from-its-text-with-rules.md); [R6](../rules.md#r6-the-domain-is-rich-and-keeps-its-invariants), [R12](../rules.md#r12-persisted-data-has-an-explicit-versioned-schema)

## Context

- **A language must have a level today.** `LanguageSkill.proficiency` is required in the domain, in the CV file, in the PDF's document and in the editor.
- **A person who skips the level loses the language.** The coach lets them skip it, then keeps the name among the texts not placed, which no screen shows after the coach. In the editor, a language typed without a level is not saved. The import leaves such a language out and says so.
- **It is decided that the language enters the CV with its name only.** A level is never invented.
- **Version 1.2 reads schema 2 strictly** and is on the App Store. Its store was run on hand-written files of each candidate form:

  | Form of the file | What 1.2 does |
  |---|---|
  | Schema 2, no `proficiency` key, or null | Calls the CV damaged and moves it to the quarantine |
  | Schema 2, a new or empty value | The same |
  | Schema 2, a separate optional list | Opens the CV without the language; its next save deletes the language |
  | Schema 3 | Reports a file from a newer version and leaves it byte for byte |

- **No screen brings a CV back from the quarantine,** so the first two forms would lose the CV for the person even after an update.
- **The app does not sync CVs,** so two devices never share a file. An older app meets a newer file only after a step back on one device: from a test build to the store's version, or an older copy of the Mac app over the same data.

## Decision

- **In the domain, the level is optional:** `LanguageSkill.proficiency` is a `LanguageProficiency?`, as a skill's level is. Nil means "not stated". `LanguageProficiency` gains no case.
- **Schema 3 is schema 2 in which a language may have no `proficiency` key.** Nothing else changes: the same keys, caps, ids and draft block.
- **The app writes schema 3 only for a CV that holds a language without a level.** Every other CV is written in schema 2, byte for byte as before, so 1.2 still opens it. The draft's versions 3 and 4 follow the same rule. When the person gives the level or deletes the language, the next save writes schema 2 again.
- **Reading stays strict.** A missing level in schema 1 or 2 is refused as today, with the same reason. In schema 3 an absent key is the only form of "not stated": a null, an empty text or an unknown level is refused. A file of schema 3 in which every language has a level opens, and its next save writes schema 2. A schema above 3 is `upgradeRequired`.
- **The coach writes the language with its name,** marked `answered`. The level has no mark, and the name is no longer kept among the texts not placed.
- **The editor saves a language with a name and no level.** The menu keeps its present choice "Not set", and the row shows the name alone. A row with neither name nor level is still no entry.
- **The document's `LanguageItem.level` is optional,** in the type and in the JSON Schema, which stays version 1: every document valid before is valid still. The builder prints `<p class="cv-language">English</p>`: no level element, no space after the name, no sign in its place.
- **The import keeps a language whose level it cannot read,** in a second step, once the words of its review notices are agreed. Until then it leaves the language out and says so, as today.

## Consequences

- No language the person names in the coach or the editor is lost for want of a level.
- **Going back is not supported, as before** (ADR 0045): a CV in schema 3 does not open in 1.2, which says the file is from a newer version. It opens again after the update, and nothing is lost.
- The store reads three schemas. The third is a small difference in the reader of schema 2, not a reader of its own.
- The import does not keep such a language yet: a PDF of ours with a language and no level is read, and the language stays among the texts not imported. Once the import keeps it, in a step of its own, the PDF reads back as that language without a level when the import's lists know its name. Another name alone is no evidence of a language (ADR 0027): it stays among the texts not imported, where the person sees it.
- Checks that hold this:
  - the released fixtures of schema 1 and 2 open and are written as before;
  - a CV with a language without a level is written in schema 3 and reads back equal; with the level given, it is written in schema 2;
  - damaged forms of schema 3 are refused with their reason, and version 4 is `upgradeRequired`;
  - the builder, the JSON Schema, the coach's mapper and the editor's mapping each have a test of a language without a level.

## Alternatives considered

- **Leave the key out in schema 2.** The smallest change, but 1.2 sets the whole CV aside as damaged. Rejected.
- **A new case, such as `unstated`.** 1.2 does the same. It would also be a level that is not one, which every switch, menu and design would have to except. Rejected.
- **A separate optional list, as the projects are stored.** 1.2 opens the CV, shows it without the language, and deletes the language at the next save without a word. It would also need a place for the order among the other languages. Projects could do so because no released version wrote schema 2 then. Rejected.
- **A new version of the draft block.** 1.2 stops as it does for schema 3, but the level is content, not draft: a CV with no draft would need one only to carry the number. Rejected.
- **Schema 3 for every CV.** Simpler to state, but 1.2 would then open no CV saved by the new version, for a difference most CVs do not have. Rejected.
- **Ask for the level again, or write a default one.** The person chose to skip it, and a default is an invented fact. Rejected.
