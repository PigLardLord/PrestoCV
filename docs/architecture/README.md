# PrestoCV architecture

This directory describes how PrestoCV is built and the rules that keep it that way. The app is built on this architecture: its code is in `PrestoCVNext/` and the packages below. What is decided and not yet in the app is said so.

Every rule here is meant to be checked by a machine: by the compiler through module boundaries, by the architecture checker, or by a test. A rule without a check is a wish. See [ADR 0006](adr/0006-enforce-architecture-mechanically.md).

| Document | Contents |
|---|---|
| [rules.md](rules.md) | The rules (R1–R19), why each exists, and how each is enforced |
| [modules.md](modules.md) | Every package and target: responsibility, allowed dependencies, platforms |
| [glossary.md](glossary.md) | The vocabulary used in code, UI copy and tickets |
| [markup-contract.md](../../CVPDFExporter/Docs/markup-contract.md) | The HTML structure designs may style, versioned |
| [adr/](adr/) | Architecture decision records |

## What the app does

- **The coach** asks one question at a time, and code puts each answer, word for word, in its field of the CV. No model writes a line of the CV ([ADR 0047](adr/0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md)).
- **Ready lines** of the person's trade come from the phrase bank that ships with the app. The person ticks the skills that are true. The phrases of the profile and of the jobs are examples: a tap copies one, and no tap puts it in the CV ([ADR 0053](adr/0053-let-the-trade-phrases-guide-the-writing-instead-of-entering-the-cv.md)).
- **Corrections:** where Apple's on-device model is available, it proposes a correction of a text the person wrote; the person accepts, edits or keeps their own.
- **Import:** pasted text, a PDF, a scan or LinkedIn's data archive becomes a CV by rules ([ADR 0027](adr/0027-import-a-cv-from-its-text-with-rules.md)).
- **Export:** a CV becomes a PDF in a chosen design.

Decided, and not in the app:
- a profile rewritten through Apple's Private Cloud Compute, when the person asks ([ADR 0049](adr/0049-let-a-cloud-model-propose-the-profile-when-the-person-asks.md));
- updates of the phrase bank from our own site ([ADR 0048](adr/0048-update-the-phrase-bank-from-our-own-site.md)): the code is there, and it stays off until the app has the keys (`BankUpdates.shipped`);
- the translation of a CV by the system, on the device ([ADR 0047](adr/0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md)).

AI tailoring and JSON Resume are removed ([ADR 0005](adr/0005-remove-ai-tailoring-and-json-resume.md)).

## Bounded contexts

| Context | Kind | Owns | Package |
|---|---|---|---|
| **CV Authoring** | core domain | The CV and its entries, their invariants and lifecycle; the ready and proposed lines of a CV; sample CVs; the reference to the chosen design | `PrestoCVCore` |
| **CV Import** | supporting | Turning a CV someone already has into a draft by rules, every value traced to its source | `PrestoCVCore` (`PrestoCVImporting`), downstream of Authoring |
| **Trade CVs** | supporting | The coach's questions and the search of the trades, the phrase bank and its signed updates, the prepared form of a trade's CV | `TradeCVs` |
| **Text Correction** | supporting | Correcting a text the person wrote, and checking the model's answer | `CVGeneratorAI` |
| **Design Catalog** | supporting | Design packages (`.mcvt`), their validation, installation, versions and listing | `CVPDFExporter` |
| **Document Rendering** | generic | Turning a document plus a design into HTML, and HTML into PDF, per platform | `CVPDFExporter` |
| **Diagnostics** | generic | The log and the support record, which carry no CV content; the trace of a test build | `DiagnosticLogging`, `DiagnosticTrace` |
| **App** | integration and presentation | Cross-context workflows, the mappers between contexts, view models, views, the composition root | `PrestoCVApp` and the Xcode app target |

## Context map

```
                 ┌──────────────────────────── App ────────────────────────────┐
                 │ Views ──▶ ViewModels ──▶ Workflows + Mappers ◀── Composition │
                 └────┬──────────────┬─────────────────┬─────────────┬─────────┘
                      ▼              ▼                 ▼             ▼
                 PrestoCVCore    CVPDFExporter    CVGeneratorAI    TradeCVs
                 (Authoring,     (Catalog,        (Correction)     (Trade CVs)
                  Import)         Rendering)
```

- `PrestoCVCore`, `CVPDFExporter` and `CVGeneratorAI` **never import each other**. Each has its own model: `CV` in Authoring, `CVDocument` in Rendering, plain text in Correction; `ImportedCV` of Import lives in Authoring's package and reads its value objects.
- `TradeCVs` depends on no other package.
- `PrestoCVCore`, `CVGeneratorAI` and `DiagnosticTrace` depend on `DiagnosticLogging`; `PrestoCVCore` also on `DiagnosticTrace`.
- Inside `CVPDFExporter`, Document Rendering is downstream of Design Catalog: it consumes validated stylesheets and palettes. That is the only edge between contexts inside that package, and it goes one way ([R1](rules.md#r1-packages-are-isolated-contexts-depend-only-along-documented-edges)).
- Translation between the CV, the document and the coach's result happens in one place: the app's integration layer (`PrestoCVIntegration`). Each mapper is exhaustive and tested ([ADR 0007](adr/0007-each-package-owns-its-model.md)).
- `CVPDFExporter` is reusable outside the app, including on a Linux backend ([ADR 0002](adr/0002-cvpdfexporter-standalone-and-portable.md)).

The targets and what each may import are in [modules.md](modules.md), with a [graph](modules.md#dependency-graph-summary).

## Layers inside a context

```
          inbound adapters (view models, CLI, server handlers)
                         │ call
                         ▼
   ┌──────────── Application: use cases, inbound + outbound ports ────────────┐
   │                     ┌──────────── Domain ────────────┐                   │
   │                     │ entities, value objects, rules │                   │
   │                     └────────────────────────────────┘                   │
   └───────────────────────────────▲─────────────────────────────────────────┘
                                   │ implement outbound ports
          outbound adapters (file storage, WebKit, FoundationModels)
```

Dependencies point inwards only. The domain knows nothing about storage, UI, localisation, platforms or time sources.

## Platforms

| Module group | iOS | macOS | Linux | Android |
|---|---|---|---|---|
| Domain, application, persistence, import core, design catalog, rendering core, correction core, trade domains and bank stores, integration, presentation | ✓ | ✓ | ✓ must build and test | ✓ must build |
| `TradeCVsBundled` | ✓ | ✓ | ✓ must build and test | |
| `PhraseBankSite`, `PhraseBankKeychain` | ✓ | ✓ | only their rules | |
| `CVRenderingWebKitSupport`, `CVRenderingPDFKitInspector` | ✓ | ✓ | | |
| `CVRenderingIOS` | ✓ | | | |
| `CVRenderingMacOS` | | ✓ | | |
| `CVDraftingFoundationModels` | ✓ 26 | ✓ 26 | | |
| Other adapters over Apple's frameworks (PDFKit, Vision, the spelling checker, StoreKit, the unified log) | ✓ | ✓ | | |
| Test-support targets of the portable code | ✓ | ✓ | ✓ | ✓ must build |
| Xcode app target | ✓ 26.5 | ✓ 26 | | |

[modules.md](modules.md) gives each target's platforms. The App Store has the iPhone and iPad app.

Linux support is not a nice-to-have. It is what proves that platform code stayed in the adapters ([R11](rules.md#r11-platform-code-lives-only-in-adapters)), and it is where the renderer for a backend will run.

Android support keeps the core reusable under the Android app's Kotlin interface. CI builds every Linux target for Android too, and [R18](rules.md#r18-pure-targets-stay-portable-to-android) keeps Apple-only modules and bundles out of the pure targets ([ADR 0026](adr/0026-keep-the-core-portable-to-android.md)).

## Migration strategy

The first version's code was not refactored in place: the new structure was built next to it, one context at a time, and the app switched to it. The rules and checks, the targets, rendering and the design catalog, CV Authoring, the app's composition and the new app in `PrestoCVNext/` are done ([modules.md](modules.md#xcode-app-target-prestocv-ios-265-macos-26)). The planned port of AI Drafting was replaced by the coach, the phrase bank and the corrections ([ADR 0047](adr/0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md)).

What remains is the last step, deleting the old code (issue #64). The legacy targets still in the repository are `PrestoCVCore` and `CVPDFExporter`; the app imports neither. They are declared only on Apple hosts and are exempt from the rules until deleted, except from those `rules.json` lists for them ([ADR 0012](adr/0012-legacy-targets-during-migration.md), [ADR 0025](adr/0025-hold-the-legacy-app-to-the-separation-rules.md)).

Changes land behind the Linux checks, the Android build and the Mac check. The Linux checks and the Android build run the steps of the GitHub Actions workflow on a Linux computer (the workflow itself runs only when started by hand) and the Apple checks run on a maintainer's Mac ([ADR 0029](adr/0029-check-pull-requests-on-the-mac-mini.md)); Xcode Cloud tests, archives and uploads the releases ([ADR 0024](adr/0024-run-apple-ci-and-releases-on-xcode-cloud.md)).

### Porting from the validation prototype

The validation prototype proved the ADRs; it is not production code. Its review ended with a fix-check round and no final gate (maintainer decision, 2026-09-28), because every part of it is reviewed again when it is ported. It lives in `Prototypes/ADRValidation/`, outside every build; the checker maps it as `excluded`.

Code ported from the prototype into the real targets is treated as new code:
- it is reviewed in full in the pull request that ports it, including the final adversarial review;
- its tests are read again, not trusted because they passed in the prototype.
