# Glossary

One word, one meaning, in code, UI copy, tickets and translations. Today "template" means several different things (a sample CV, a visual design, a file type); that ends here.

| Term | Meaning | Not to be confused with | Context |
|---|---|---|---|
| **CV** | The aggregate the user edits: personal details plus ordered sections of entries. Identified by a `CVID`. | "Resume" (don't use it in copy), "document" | Authoring |
| **CV title** | The user's private label for a CV ("iOS Dev – Apple"). It is never printed. | The person's professional title | Authoring |
| **Professional title** | The role printed under the person's name. | CV title | Authoring |
| **Entry** | One item of a section: an experience, an education, a skill, a language, a certification, a profile link, a project. | — | Authoring |
| **Period** | A structured start (month or year precision) and an end that is a date, "current", or "ended, date unknown". Never free text, never an invented date. | — | Authoring |
| **Coach** | The questions that make a CV, asked one at a time, written in code and in the string catalog, never by a model. | — | Trade CVs |
| **Phrase bank** | The ready lines of each trade and market that the coach and the ready lines page offer. | Trade form (the prepared CV of a trade) | Trade CVs |
| **Correction** | A proposal for a text the person wrote, from the on-device model, kept only if code's check passes. | Text decision (what the person did with it) | Correction |
| **Sample CV** | Example content a user can start from. | Design (formerly both were called "template") | Authoring |
| **Draft** | A CV made by the app and not stored yet: a blank one, an example, the coach's result or an import (`CVDraft`). | Draft block (`DraftBlock`: what a stored CV keeps beside its content) | App |
| **Import** | Turning a CV someone already has (pasted text, a PDF, a scan, LinkedIn's data archive) into a draft by rules, every value quoted from what was read. The editor stores it by itself. | — | Import → Authoring |
| **Source document** | `SourceDocument`: the imported text in reading order, with its blocks and, from a PDF, their page, box and style. Every value of an import points to a span of it. | Document (`CVDocument`) | Import |
| **Review list** | The values of an import that the rules are unsure of, each with its reason, for the user to check. | — | Import |
| **Proposed line** | A line of a trade's CV that the coach suggests for a CV (`LineProposal`): a skill, or, in a CV made with version 1.2, also a duty under a job or a sentence of the summary. It waits in the draft block beside the content, with a gap where an answer of the person is missing, and is never printed. The person confirms it into the content, or removes it. | Ready line (not yet touched) | Authoring |
| **Ready line** | A line of the phrase bank as it stands for a CV (`ReadyLine`): offered, chosen and waiting for a value, taken into the CV, or removed. It becomes a proposed line only when the person touches it. | Suggestion | Authoring |
| **Example phrase** | A curated line of the phrase bank for the profile or for a duty, whole and with no value missing (`PhraseExample`). The person reads it beside what they write, and a tap copies it; it never enters the CV by itself. | Proposed line (enters the CV once confirmed) | Authoring |
| **Confirmed line** | The record of a proposed line the person confirmed (`ConfirmedLine`): its line id, source, form hash and the exact text written. It lasts while that line is in the content: an edit makes the line the person's own, and the coach never proposes it again by itself for that CV. | — | Authoring |
| **Composed profile** | The CV's summary that code proposes (`ComposedProfile`), with no model: the profile lines the person ticked, their years, the qualities they chose and what they wrote, joined in that order, each sentence with where it comes from. It enters the CV only when the person uses it, and is then marked `composed` until they change it. | Proposed line (one line of the bank) | Authoring |
| **Text decision** | What the person decided on one line they wrote (`TextDecision`): the proposed correction used, used after an edit, or refused, or a sentence that seemed cut off left as it is. It keeps the text as written, is saved with the CV, and goes when the person changes that line. | Confirmed line (a line of the bank the person ticked) | Authoring |
| **Manifest** (of the phrase bank) | The signed list of every file of the bank (`BankManifest`), with its epoch and its version ([ADR 0048](adr/0048-update-the-phrase-bank-from-our-own-site.md)). | Design package's manifest | Phrase bank |
| **Root message** | A message signed by the paper recovery key (`RootMessage`), the only one that changes the signing key (`key`) or ends its use (`stop`). | Manifest | Phrase bank |
| **Epoch** | The number of a root message, one above the one before. It names the signing key in use, or that there is none after a `stop`; versions of the manifest count from 1 in each. | Version, generation | Phrase bank |
| **Generation** | The number of the recovery key. A new one starts a new path on the site and a new chain of root messages, and drops what the old one left on a device. | Epoch | Phrase bank |
| **Floor** | The highest epoch and version a device accepted, with that manifest's fingerprint (`BankFloor`). Kept apart from the state, it only rises within a generation: a device takes nothing below it. | — | Phrase bank |
| **Current list** | The files a device may use, and nothing else (`BankList`): those of the newest of the bundled manifest, the accepted one and the last `stop`. There is none while all of them are below the floor, or while the floor is lost and the site has not given a manifest since. | Approved list (what a manifest is made from) | Phrase bank |
| **Check of the site** | Reading the root messages and the manifest, once a day or an hour after a failure (`BankRefreshRecord`). A refresh makes one when it is due, and then takes the files the device lacks. | Refresh (the whole), check of a file | Phrase bank |
| **Set aside** | Of a file of the bank: it matches its hash and breaks a rule, so this build of the app does not use it nor ask for it again. | Not received (asked for again), quarantined | Phrase bank |
| **Text not imported** | The text of an imported document that fits no field. It is shown to the user, ready to copy, never dropped. | — | Import |
| **Unsaved CV** | A CV created in the editor that has never been saved (revision 0): a blank CV or an example until its first change, which the editor stores by itself (`Autosave`). In code: `NewCV`. | Draft | Authoring |
| **Design** | The visual look of an exported CV: layout, CSS, typography. What the UI calls it. | Sample CV | Design Catalog |
| **Design package** | The `.mcvt` file that carries a design: manifest, CSS, preview image. | — | Design Catalog |
| **Bundled design** | A design package shipped inside `CVBundledDesigns`. | Installed design | Design Catalog |
| **Installed design** | A design package in the design store, bundled or imported. | — | Design Catalog |
| **Imported design** | An installed design that came from a package someone supplied. It never takes the identifier of a bundled design. | Bundled design | Design Catalog |
| **Design origin** | `bundled` (installed by the sync) or `imported` (installed by an import). The store records it, outside the package, because a package is untrusted. | — | Design Catalog |
| **Palette** / **Font scheme** | Customisations of a design. They get their own names in the UI (colour names, typeface names), never a design's name. | Design | Design Catalog |
| **Default palette** / **Default fonts** | The palette (`NamedPalette`: ink, slate, ocean, plum, bordeaux) and font scheme a design's manifest names, which a CV with no choice gets. Every named palette passes the `Palette` contrast rule. | — | Design Catalog |
| **Design choice** | The design, palette and font a CV uses, stored on the CV. The legacy CV file keeps it as the `look` key (`CVLook`). | — | Authoring (as opaque identifiers) |
| **Document** | `CVDocument`: the input of rendering, the published language of `CVPDFExporter`. | CV | Rendering |
| **Document language** | The language a CV is written and printed in. It can differ from the app language. | App language | Authoring, Rendering, Correction |
| **Preview** | HTML rendered on screen from the same pipeline and policy as the PDF. | — | Rendering |
| **Render policy** | Required fields and page limits, the same for preview and export. | — | Rendering |
| **Workflow** | An app-level use case that spans contexts (export a CV, import one, correct a text). | Use case (single context) | App integration |
| **Design system** | The app's own look, kept in `PrestoCVNext/DesignSystem`: roles, tokens and shared components, with the checks that hold them ([ADR 0044](adr/0044-keep-the-look-in-one-folder-of-named-roles-and-shared-components.md)). | Design (the look of an exported CV) | App UI |
| **Look value** | A font, a colour, a symbol name, a look number, an animation or a surface written in the app's code. Legal only in the design system's folder. | Design choice (the legacy `look` key, `CVLook`), and the `Look…` views of Export, which show a CV's design | App UI |
| **Role** (of the design system) | A name for what a value marks: a font role, a colour role, a symbol role. | Professional title | App UI |
| **Token** | A named measure of the design system: a spacing, a size, a corner radius. | — | App UI |
| **Component** | A shared view of the design system that owns one repeated pattern and its accessibility. | — | App UI |
| **Screen** (in the design system's rules) | A Swift file of the app outside `PrestoCVNext/DesignSystem`. | — | App UI |

## UI copy in other languages

Translations follow the same vocabulary. The catalog carries one agreed term per concept and per language:
- Italian: CV, *design*, *CV di esempio*, *bozza*.
- German: *Lebenslauf* consistently, never mixed with "CV".

Each language uses its own capitalisation rules: sentence case in Italian and German, not English title case. Issue #43 tracks the full review.
