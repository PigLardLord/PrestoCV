# Architecture decision records

An ADR records one decision: the context that forced it, what was decided, and what it costs.

- **While their branch is open, ADRs are drafts.** They are corrected as reviews find problems, including the ones already marked Accepted. "Accepted" there means the maintainer has taken the decision; the text can still be refined.
- **Once the branch is merged, an ADR is immutable.** A changed decision gets a new ADR that supersedes the old one, and the old one's status says so. Only editorial changes that leave the decision as it was are allowed afterwards: wording, links, how people and machines are named, and moving the measurements behind a decision to an evidence appendix.
- **Evidence appendices** are in [evidence/](evidence/), named like their ADR. The ADR keeps the decision and the figures it rests on, in short; the appendix keeps every number as it was measured.
- **An ADR is binding only once it is Accepted and merged.** Proposed ADRs describe the intended target and guide the prototype, but they are not rules yet.

Status is one of **Proposed**, **Accepted**, **Superseded by NNNN**, **Rejected**.

| # | Decision | Status |
|---|---|---|
| [0001](0001-architecture-before-bug-fixing.md) | Define and enforce the target architecture before fixing bugs | Accepted |
| [0002](0002-cvpdfexporter-standalone-and-portable.md) | CVPDFExporter is a standalone package, portable to a Linux backend | Accepted |
| [0003](0003-one-pdf-renderer-per-platform.md) | One PDF renderer per platform behind a shared port | Accepted |
| [0004](0004-native-multiplatform-app.md) | The app is native SwiftUI on iOS and macOS | Accepted |
| [0005](0005-remove-ai-tailoring-and-json-resume.md) | Remove AI tailoring and JSON Resume; optimisation will come from external APIs | Accepted |
| [0006](0006-enforce-architecture-mechanically.md) | Enforce the architecture with target boundaries, a syntax-based checker and a shrinking baseline | Accepted |
| [0007](0007-each-package-owns-its-model.md) | Each package owns its model; translation happens only in the app's integration layer | Accepted |
| [0008](0008-single-composition-root.md) | A single composition root in the app | Accepted |
| [0009](0009-persisted-schema-v1.md) | Persisted CVs use a versioned DTO, schema v1, strict decoding, revisions and a store lock | Accepted |
| [0010](0010-ui-free-presentation-package.md) | View models live in a UI-framework-free package target | Accepted |
| [0011](0011-typed-html-builder.md) | Generate document HTML with a typed builder; designs are allow-listed CSS only | Accepted |
| [0012](0012-legacy-targets-during-migration.md) | Keep legacy targets out of Linux builds and out of the rules until deleted | Accepted |
| [0022](0022-ship-legacy-app-as-v1.md) | Ship the legacy app, fixed, as version 1 | Accepted |
| [0023](0023-ground-the-ai-draft-in-the-description.md) | Ground the AI draft by quoting the description and explaining every word | Accepted |
| [0024](0024-run-apple-ci-and-releases-on-xcode-cloud.md) | Run the Apple CI and the releases on Xcode Cloud | Accepted |
| [0025](0025-hold-the-legacy-app-to-the-separation-rules.md) | Hold the legacy app to the separation of views, view models and rules | Accepted |
| [0026](0026-keep-the-core-portable-to-android.md) | Keep the core portable to Android | Accepted |
| [0027](0027-import-a-cv-from-its-text-with-rules.md) | Import a CV from its text with rules, in a portable core, every value traced to its source | Accepted |
| [0028](0028-check-each-personal-claim-of-the-ai-draft-again.md) | Check each personal claim of the AI draft again with the on-device model | Accepted |
| [0029](0029-check-pull-requests-on-the-mac-mini.md) | Check pull requests on the Mac mini | Accepted |
| [0030](0030-log-through-one-interface-that-carries-no-cv-content.md) | Log through one interface that carries no CV content | Accepted |
| [0031](0031-let-the-ai-draft-write-around-the-facts.md) | Let the AI draft write around the facts | Accepted |
| [0032](0032-record-each-step-of-the-ai-draft-and-the-import-in-test-builds.md) | Record each step of the AI draft and the import in test builds | Proposed |
| [0033](0033-change-the-legacy-app-only-to-fix-the-published-version.md) | Change the legacy app only to fix the published version | Accepted |
| [0034](0034-read-a-text-that-is-already-a-cv-with-the-import.md) | Read a text that is already a CV with the import, not the AI | Accepted |
| [0036](0036-build-the-draft-from-prepared-lines-of-each-trade.md) | Build the draft from prepared lines of each trade that the person confirms | Superseded by 0047 |
| [0039](0039-keep-long-work-off-the-main-actor.md) | Keep long work off the main actor | Accepted |
| [0040](0040-sell-tips-through-the-app-store-only.md) | Sell tips through the App Store only | Accepted |
| [0041](0041-keep-secrets-out-of-the-repository.md) | Keep secrets out of the repository | Accepted |
| [0042](0042-scan-each-push-with-gitleaks.md) | Scan each push with gitleaks | Proposed |
| [0043](0043-keep-a-bounded-record-of-the-log-for-support.md) | Keep a bounded record of the log for support | Proposed |
| [0044](0044-keep-the-look-in-one-folder-of-named-roles-and-shared-components.md) | Keep the look in one folder of named roles and shared components | Accepted |
| [0045](0045-give-every-entry-of-a-cv-an-id-and-store-it-in-schema-2.md) | Give every entry of a CV an id, and store it in schema 2 | Accepted |
| [0046](0046-update-the-trade-cvs-between-releases.md) | Update the trade CVs between releases | Superseded by 0048 |
| [0047](0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md) | Let the person write the CV, with the coach's questions and a bank of ready lines | Accepted |
| [0048](0048-update-the-phrase-bank-from-our-own-site.md) | Update the phrase bank from our own site | Accepted |
| [0049](0049-let-a-cloud-model-propose-the-profile-when-the-person-asks.md) | Let a cloud model propose the profile, when the person asks | Accepted |
| [0050](0050-print-a-cv-in-two-columns-when-its-design-asks-for-a-side-column.md) | Print a CV in two columns when its design asks for a side column | Accepted |
| [0051](0051-compare-a-pdf-with-what-can-be-read-back-from-it.md) | Compare a PDF with what can be read back from it | Accepted |
| [0053](0053-let-the-trade-phrases-guide-the-writing-instead-of-entering-the-cv.md) | Let the trade phrases guide the writing instead of entering the CV | Accepted (by the owner, 2027-01-02) |

New ADRs copy [template.md](template.md).
