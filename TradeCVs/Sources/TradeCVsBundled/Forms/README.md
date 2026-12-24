# Bundled trade forms

The trade CVs that ship with the app, read as resources with no network (docs/architecture/modules.md, `TradeCVsBundled`).

- One folder per market, named as the market (`it-IT`, `de-DE`, `en-GB`, `en-IE`, `es-ES`, `fr-FR`, `pt-PT`), and one form per trade in it: `<market>/<trade>.json`, where `<trade>` is the form's own `trade` and its `market` is the folder's.
- `approved.json` is the list of the forms the owner has read and approved: for each, its market, its trade, the SHA-256 of the file, the day of the owner's yes and where it was given. A form that is not on it, an entry whose form is not here, and a form that changed after the yes fail `ApprovedListTests`. A release archive runs those tests and holds the forms it ships to this folder, byte for byte (`Tools/Release/check-archive-trade-forms.sh`, #873), so such a form never reaches TestFlight.
- A form's questions are asked in the app by catalog keys made from its tokens: every key needs a text in each app language of `PrestoCVNext/Resources/Localizable.xcstrings` before the form ships (`TokenKeyTests`).

No form is approved yet, so none is here. To add one: get the owner's yes on the form's file as it will ship, copy it to `<market>/<trade>.json`, add its entry to `approved.json` with `sha256sum <file>` (`shasum -a 256 <file>` on a Mac), and add the texts of its tokens to the catalog.
