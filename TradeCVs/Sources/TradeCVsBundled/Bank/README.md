# Bundled files of the phrase bank

The ready lines that ship with the app, read as resources with no network (ADR 0048; docs/architecture/modules.md, `TradeCVsBundled`).

- One file per market and part, `<market>.<part>.json`, copied byte for byte from `bank/` of the data repository ([PrestoCV-data](https://github.com/PigLardLord/PrestoCV-data)) once the owner has approved it there. Never edit one here: change it there first.
- A file has 1 MiB at most (`BundledPhraseBanks.fileLimit`).
- `approved.json` lists the approved files: for each, its market, its part, the SHA-256 of the file, the day of the owner's yes and where it was given. A file that is not on it, an entry whose file is not here and a file that changed after the yes fail `ApprovedBankTests`. A release archive runs those tests and holds the files it ships to this folder, byte for byte (`Tools/Release/check-archive-trade-forms.sh`). The signed manifest takes the list's place with #868.
- The files are under the [Creative Commons Attribution 4.0 International licence](https://creativecommons.org/licenses/by/4.0/), not the Apache License; `NOTICE` names their sources, and the app's Licences screen credits them.

To add or replace a file: copy it from the data repository's approved commit, and write its entry with `sha256sum <file>` (`shasum -a 256 <file>` on a Mac). A file that draws on a source not credited yet needs its notice in `NOTICE` and in `PrestoCVNext/Resources/Licences.json`.
