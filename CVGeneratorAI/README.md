# CVGeneratorAI

The package of AI Drafting. It holds the correction of a text the person wrote, on the device
([ADR 0047](../docs/architecture/adr/0047-let-the-person-write-the-cv-with-the-coach-and-a-bank-of-ready-lines.md)).

| Target | What it does |
|---|---|
| `CVDrafting` | The correction, the check of the model's answer, and their ports. |
| `CVDraftingFoundationModels` | Corrects a text with Apple's FoundationModels. Apple hosts only. |
| `CVDraftingSpellChecker` | The words a language has, from the system's spelling checker. Apple hosts only. |

[docs/architecture/modules.md](../docs/architecture/modules.md) describes each target and what it may import.

## Testing

```bash
swift test
```

On Linux only `CVDrafting` and its tests exist.

## License

Part of PrestoCV. Copyright 2026 Giovanni Trovato. Licensed under the Apache License, Version 2.0: see [LICENSE](../LICENSE) and [NOTICE](../NOTICE) at the repository root.
