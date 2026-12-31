# App Store listing

The texts of PrestoCV's App Store product page for version 1.2, one section per App Store localization, and the notes for App Review. They are entered by hand in App Store Connect, so this file is the versioned copy: a change to the listing changes this file first.

- **Where they go.** In App Store Connect, the name and the subtitle are under App Information. The keywords, the promotional text, the description and the screenshots are under the version (1.2), for each localization. The notes for App Review are under App Review Information, at the bottom of the version page.
- **Limits.** Name and subtitle: 30 characters. Keywords: 100 bytes of UTF-8, each keyword longer than two characters, separated by commas without spaces. Promotional text: 170 characters. Description, What's New and review notes: 4,000 characters. App Review Guideline 2.3.7 rules out prices and "free" claims in the name, the subtitle and the screenshots, and competitors' names in the keywords; guideline 2.3.1 asks for review notes that say specifically how to reach every feature.
- **What's New.** Version 1.2 is an update, so it has the field, and the text covers what is new since 1.1.4: a short lead line and up to six lines of what a person notices, in this order: the questions that make a CV (issue 718), the ready phrases (issue 720; Italian and English only, the languages that have them), "Proposed summary" (issue 719), the app's own texts for Spain and Portugal in those two localizations (issue 590), and two fixes: the last line of a long text, and the name of a CV renamed while it is open. It names no price, no "free" and no AI draft. The checker still lets What's New, and no other field, name the AI draft of version 1.0.
- **Counts.** The source checks (`Tools/SourceChecks`, `StoreListing`, run by `swift test --package-path Tools/SourceChecks`) count every text of this file, check it against those limits, and check that the table under [Character counts](#character-counts) is current. After changing a text, run `swift run --package-path Tools/SourceChecks store-listing-counts --write` from the repository root: it rewrites the table, and `swift test` then checks the texts.
- **What each claim rests on.** Every feature named here is in the app as it ships (the new app, `PrestoCVNext/`), and the checker fails on a word of a feature that 1.2 lacks: the AI draft, Apple Intelligence, the on-device model and the Mac. The corrections of the person's own texts (issue 993) do use Apple Intelligence, on the device: the notes for App Review name it for them. The camera scan, the scanned PDF and the LinkedIn import are in the app, so their words are allowed. The words, with the reason of each, are in `Tools/Release/store-listing-retired-words.json`; a locale still written for 1.0 would be on its list of pending locales until its texts were rewritten (the list is empty: every locale has its 1.2 texts), and the checks refuse a list with a locale that the target branch's list lacks (read with `git show origin/<target>:…`, from the ref in `PRESTOCV_TARGET_REF`), so the list only shrinks. The pull request that changes this file lists the file of each claim.
- **The copy is written for each market, not translated.** The register follows the app's own texts: "Sie" in German, "vous" in French, "tu" in Italian and Spanish, "você" in Brazilian Portuguese, and the third person without "você" in European Portuguese, as Portuguese marketing copy does. The French texts put a no-break space (U+00A0) before a colon and inside « », as French typography does: keep it when copying them.

## Settings for every localization

| Setting | Value |
|---|---|
| Primary category | Business (already set) |
| Secondary category | Productivity (already set) |
| Age rating | 4+ (already set) |
| App Privacy | Data Not Collected (already set) |
| Support URL | `https://prestocv.app/support.html`, from version 1.1.4 (until 1.1.3 it was the home page). Apple requires the support page to show contact information: it gives `support@prestocv.app`, which must deliver to the maintainer before the app is submitted. |
| Marketing URL | `https://prestocv.app` (already set). |
| Privacy Policy URL | `https://prestocv.app/privacy.html`, in every localization (already set). |
| Sign-in required (App Review Information) | No |
| Screenshots | iPhone and iPad sets. Each caption is a title and a line below it, written `Title | Line below`: the title says what the person gets, the line says how. The captions of each locale name the iPhone; in the iPad set, "iPhone" becomes "iPad", and the rest of the sentence stays as it is in every language. |

## Localizations

| App Store Connect localization | Code | Why |
|---|---|---|
| English (U.S.) | en-US | The primary language. The default of the United States storefront. |
| English (U.K.) | en-GB | The default of the United Kingdom and Ireland, and an additional language of Germany, Austria, Switzerland, Italy, France, Spain, Portugal, Brazil, Mexico and the rest of Latin America in Apple's storefront table. The name and the subtitle are the ones already set; the description and the captions say "CV" only, as British usage does. |
| German | de-DE | The default of Germany, Austria and Switzerland. |
| Italian | it | The default of Italy. App Store Connect's code for Italian has no region. |
| Spanish (Spain) | es-ES | The default of Spain. |
| Spanish (Mexico) | es-MX | Worth it: Apple's storefront table makes Spanish (Mexico), not Spanish (Spain), the default language of Mexico and of every Spanish-speaking storefront of Latin America, and an additional language of the United States. The app's Spanish reads naturally there ("tú", "Agrega"). Its copy uses Latin American usage: "vacante", "hoja de vida". |
| French | fr-FR | The default of France. |
| Portuguese (Portugal) | pt-PT | The default of Portugal. From 1.2 the app has its own texts for Portugal (#590), so the copy can quote its buttons. |
| Portuguese (Brazil) | pt-BR | Worth it: it is the default language of Brazil and an additional language of the United States, and it is the variety of the app's `pt` texts, so the listing and the app match. |

## Screenshots

Six screenshots per localization and device, one per caption, in the order of the captions. A tool makes them, so that the next version makes them again in the same way.

| # | Screen |
|---|---|
| 1 | My CVs: a complete CV and three copies of it adapted to other jobs. On an iPad, the complete CV is open beside the list. |
| 2 | The editor of the complete CV of screen 1, from the card of the person at its top. |
| 3 | "Import a CV" with the text of a CV pasted in. |
| 4 | "New CV" with its ways to start: "Answer a few questions" first, then "Paste or import a CV", "Start from an example" and "Start with a blank CV". |
| 5 | "Export CV": the preview of the PDF, "Template" with "See all", "Colours" and "Fonts" under it (beside it on an iPad), the card "Headings language" and "Send or save PDF" at the bottom. The sheet asks for no missing detail. |
| 6 | The share sheet over the export sheet, with the PDF and its headings in the CV's language. |

- **Sizes.** The tool makes up to three sets. Version 1 has two: `iphone`, 1320 × 2868 (iPhone 17 Pro Max), the iPhone 6.9-inch set (`APP_IPHONE_69`), and `ipad`, 2064 × 2752 (iPad Pro 13-inch), the iPad 13-inch set (`APP_IPAD_PRO_3GEN_129`). App Store Connect scales the 6.9-inch images to the smaller iPhones. The third, `iphone-6.3`, 1206 × 2622 (iPhone 17 Pro, `APP_IPHONE_61`), is made only if `asc-prestocv validate` reports an iPhone set missing after the upload, as Apple's "Screenshot specifications" (developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications, read on 2026-10-18) name an "iPhone with Dynamic Island (medium display)" set. The sizes each type takes are the ones `asc-prestocv screenshots sizes --all` lists (read on 2026-10-26). The images are PNG without an alpha channel, which Apple rejects.
- **Languages.** The screenshots are in the eight languages of the app: en, de, es, es-ES, fr, it, pt and pt-PT. The app has its own texts for Spain and Portugal (#590), so es-ES and pt-PT have screenshots of their own, and a run that lacks them fails rather than use those of es or pt. es-MX and pt-BR use the screenshots of es, on a phone of Mexico, and pt, on a phone of Brazil; en-GB uses those of en with its own captions.
- **People.** One fictional person per language: Emily Parker (en), Lena Hoffmann (de), Lucía Martínez (es, from Mexico), Marta Ruiz Ortega (es-ES), Camille Laurent (fr), Giulia Conti (it), Ana Ferreira (pt, from Brazil), Tiago Moreira (pt-PT). Their employers and schools are made up, their e-mail addresses are at example.com, and each phone number reaches nobody: the American one is in the 555-0100 to 555-0199 range kept for fiction, the German one among the numbers the Bundesnetzagentur keeps for films and plays, the French one among the numbers ARCEP keeps for audiovisual works, and the Italian, Mexican, Spanish, Brazilian and Portuguese ones, where no such range exists, are all zeros. Their complete CVs are in `PrestoCVNextUITests/ScreenshotPeople.swift`.
- **Capture.** `StoreScreenshotsUITests`, in the new app's UI-test target `PrestoCVNextUITests`, one test per language. Each screen is a launch of its own, with the distribution of an App Store build (`-PrestoCVNextDistribution production`): `-PrestoCVNextEmptyStorage` gives the launch a new, empty folder, and `-PrestoCVNextSeed` hands the app the CV files of the screen, in Base64, which it writes into that folder, each file whole, before it reads it. Both launch arguments are read only by a Debug build. The test finds the buttons by the app's own texts, which the tool hands over from `PrestoCVNext/Resources/Localizable.xcstrings` (the test does not read the source tree; a key the tool did not hand over stops the test and names the key), and attaches each screen at the simulator's resolution once the element it shows has come to rest: nothing waits for a fixed time. It is in no test plan that CI runs: the `PrestoCV` plan skips it, the `CI` plan has no UI tests, and only the `StoreScreenshots` plan holds it. That plan turns test timeouts on, so that the 30 minutes each language's test is given (`executionTimeAllowance`) end a test that hangs; without the setting Xcode ignores the allowance. Before it builds anything, the tool checks that the `StoreScreenshots` plan selects that test class in that target, and that the class has the test of each language asked for; otherwise it stops and names what is missing.
- **Compose.** `Tools/Release/compose-store-screenshots.swift`, in Swift with Core Text and the system font, puts each caption above its screenshot on the app's dark green (#0A403B), with a glow of the accent (#00DAC3) and a plain rounded frame: no picture of a device. The title is set large and bold, in at most two lines, and the line below it smaller, in at most three. All the titles of a locale and device get one size, and all its lines below another: the largest at which each fits, or a little smaller where that lets them break much better. The line breaks go after a sentence or a clause where they can, and not after a short word such as "a" or "der"; apostrophes are set as ’, and "Apple Intelligence" stays on one line. The titles start at the same height, and the screenshot stays in the same place, on every image of a device.
- **Regenerating them.** On a Mac with Xcode 27 or later, from the repository:

  ```bash
  Tools/Release/store-screenshots.sh --output ~/Desktop/PrestoCV-screenshots --devices iphone,ipad
  ```

  The images are in `<output>/<locale>/<device>/NN.png`, and `<output>/contact-sheet-<device>.png` shows every locale of a device at a glance: look at each one before uploading. `--languages de,es-ES` captures some languages only. After a caption changes, run `swift test --package-path Tools/SourceChecks`, then the same command with `--compose-only`, which composes the captures again without the simulator, and refuses unless all six captures of every language and device asked for are there (it prints when they were taken); `--listing <file>` takes the captions from another copy of this file, such as a change still under review. A capture run starts by clearing the folders in `captures/` of the devices and languages it was asked for, before it looks for a simulator, builds or erases anything, so that a run that fails at any step leaves none of them for a `--compose-only` to take, and no capture of an earlier run is ever composed with the captions of this one. The six captures of a language are copied into `<language>.partial` and renamed once all six are there, so a copy that fails leaves no file of that language. A language whose test fails (or attaches fewer than six screenshots) keeps none; the other languages are still run, and then the run ends before the composer. The composer takes exactly six captions for each locale and checks that each capture has the size of its device, before it writes anything. It makes the whole output in `<output>/.compose-staging` and puts it in place only when all of it is made, replacing each `<locale>/<device>` folder and each contact sheet whole, so that a run that fails at any step (a capture missing for a later locale or device, a write that fails, a folder that cannot be replaced) leaves the output of the earlier run as it was, with no half-made folder next to it. A run that is killed while it puts the output in place may leave only part of the set, in an empty output folder too, where nothing is moved aside: so the composer writes `<output>/.compose-promoting`, which lists the items, before the first move, and removes it after the last, the contact sheets included. While it is there the next run refuses and says why: look at the items it lists (`<output>/.compose-previous` holds what that run had replaced, if it had replaced anything), put back or remove them, then remove the file and `.compose-previous`, and run again. A capture run that is killed leaves the captures of the languages it had finished, whole, and none of the language it was in or of those after it: the captures it replaces were cleared when it began, and a language is put in place by a rename. The arguments are checked first, before the lock is taken or any simulator is erased. Each language takes about two and a half minutes per device. The tool erases and boots its own simulators, named `PrestoCV store <device>` (`--simulator-prefix` changes the name, which must still start with `PrestoCV store`: the tool erases every simulator of that name, so no other simulator may carry it), one run at a time (a second run exits with 75 while the first lives, or while the capture of a first run that was killed still goes on, and an interrupted run puts its simulator back), each language in its own language and region, so that the share sheet speaks it too: the status bar at 9:41 (09:41 in the regions that write the hour with two digits), full battery and signal, the light appearance, and no autocorrection or spell check. On iPad the status bar also shows a date, 9 January 2007 in every image, and the name of the app. The simulator writes that date in English in every language, so the composer writes it again in the language of the capture, Spain and Portugal apart, as the iPad writes it, and refuses a capture whose status bar does not show the time, the date and the name on a plain background, a date that leaves no room for the name, and a language it has no date for.

## Character counts

Characters are Unicode characters; keywords are counted in UTF-8 bytes, which is Apple's limit for them. Captions are counted one by one, the title and the line below apart; the column shows the longest of each (title limit 30, line limit 80, set by the checker so that they fit the screenshot).

<!-- counts:start -->
| Locale | Name (30) | Subtitle (30) | Keywords (100 bytes) | Promotional text (170) | Description (4000) | Captions (longest title / line) | What's New (4000) |
|---|---|---|---|---|---|---|---|
| en-US | 27 | 29 | 98 | 140 | 2288 | 23 / 60 (6 captions) | 666 |
| en-GB | 27 | 29 | 98 | 140 | 2279 | 23 / 60 (6 captions) | 669 |
| de-DE | 30 | 30 | 96 | 163 | 2595 | 26 / 67 (6 captions) | 657 |
| it | 24 | 29 | 99 | 158 | 2423 | 21 / 67 (6 captions) | 651 |
| es-ES | 28 | 26 | 93 | 159 | 2287 | 25 / 62 (6 captions) | 589 |
| es-MX | 28 | 26 | 97 | 150 | 2283 | 25 / 59 (6 captions) | 528 |
| fr-FR | 25 | 28 | 91 | 170 | 2568 | 27 / 69 (6 captions) | 582 |
| pt-PT | 30 | 29 | 94 | 149 | 2314 | 24 / 59 (6 captions) | 600 |
| pt-BR | 28 | 29 | 95 | 149 | 2235 | 24 / 56 (6 captions) | 551 |

Notes for App Review: 3995 characters (4000).
<!-- counts:end -->

## Notes for App Review

In English, once for every localization, under App Review Information → Notes. The button names are the app's English texts.

```text
PrestoCV is a CV maker for iPhone and iPad. It has no account, sign-in, subscription or ads, so no demo account is needed. Its only in-app purchase is an optional tip jar (see TIPS).

START
1. The first launch offers the ways to start: "Answer a few questions" (see NEW IN 1.2), "Paste or import a CV", "Scan a CV" (on a device with a camera), "Start from an example" (pick one) and "Start with a blank CV". Later, "New CV" in "My CVs" opens the same choices.
2. Edit any section; the editor saves by itself ("Saved on this device" under the title). In "My CVs", touch and hold a CV for "Duplicate", "Rename" and "Delete". Examples have no name or contact details: add them before exporting.
3. "Export" in the editor opens "Export CV": the PDF, with "Template", "Colours" and "Fonts"; each choice updates the PDF.
4. "Send or save PDF" at the bottom opens the share sheet.

IMPORT
- "Paste or import a CV" opens "Import a CV": paste a CV's text with the system's paste button, tap "Choose a PDF" and pick one from Files (a scanned PDF is read too).
- "Scan a CV" opens the camera (asked for at the first scan) and reads the pages.
- Open in: open a PDF from Files in PrestoCV and the import starts; if the open CV has changes it cannot save, the app first asks "Import the PDF?".
- "Choose LinkedIn’s archive" shows how to request LinkedIn's data export; "Choose the ZIP" opens Files. There is no LinkedIn sign-in.
- After an import, "What to check" in the notice above the form opens "Check the import": the values to check and, under "Not imported", the text that fits no field.
- If a PDF, scan or ZIP cannot be read, the alert can offer "Contact Support": an email with the support file; the CV is attached only if the user turns it on.
- The CV is read on the device; nothing is uploaded.

NEW IN 1.2
- "Answer a few questions" is the first way to start. Pick the CV's language, then find a job under "Search for your job", or go on without one. Each question has a field or answers to tap, and "Skip"; tap an answer to change it.
- Ready phrases: in a CV in English choose "iOS developer". The card under the name in the editor opens "Phrases for your CV": tick a phrase to add it. The phrases are inside the app.
- "Proposed summary" under the summary joins the person's own answers by fixed rules, on the device.
- Corrections: with Apple Intelligence on, misspell a word in a job's description, in a CV made with the questions, then go back. The card in the editor opens the corrections, made on the device; the person accepts or refuses each.

AFTER AN UPDATE FROM 1.0.x
- The first launch after an update from 1.0.x finds the earlier CVs and opens them in the editor. If a CV lost a field (never on a fresh install), the sheet "Imported with changes" lists "What was left out" and "To check". "Not now" closes it and keeps the old copies.

TIPS
- In "My CVs" (the first screen), tap the gear button "Settings" at the top left, then "Support PrestoCV". The screen shows "Small tip", "Medium tip" and "Large tip" with their prices. They are consumable In-App Purchases approved with version 1.1. A tip unlocks nothing.
- If the App Store cannot be reached, that screen says so and offers "Try again".

NETWORK AND DATA
- The app makes no network requests of its own and has no third-party SDKs or analytics. The only network use is the App Store's own, through StoreKit, for the tips and the rating request. The PDF is rendered on the device.
- CVs and answers are stored only in the app's container on the device. A PDF leaves the device only when the user shares it.
- Settings > "Contact support" shows a small technical file kept on the device (versions, device type, recent event codes; no CV text). "Write with the file attached" opens the mail composer with it, removable; "Write without the file" attaches nothing. The file leaves the device only if the user sends it.
- The privacy label "Data Not Collected" is therefore accurate: the app collects no data and does not track.
```

## In-app purchases: the tips

Settings → Support PrestoCV offers three tips from version 1.1, and the notes for App Review name the tip jar and say how to reach it. The row is always in Settings, with no question to the store: the tip jar it opens shows the three tips with their prices, or says why there are none (the store is loading, cannot be reached, offers none now, or this device may not pay). In a build whose store has no tips to sell (a TestFlight build without tips) the tip jar says that no tips are available, and the tips appear by themselves, with no new build, once they are approved. A tip is a one-time thank you: it unlocks nothing, and the app works the same with or without one. In App Store Connect they are under Monetization → In-App Purchases; each one is submitted with the first version that offers it. The product identifiers are the app's (`PrestoCVApp/Sources/PrestoCVTipsStoreKit/StoreKitTips+Offers.swift`) and those of the StoreKit test file (`TestPlans/StoreKit/Tips.storekit`).

| Tip | Product identifier | Reference name | Type | Price |
|---|---|---|---|---|
| Small | `com.PigLardLord.prestocv.tip.small` | Tip small | Consumable, no Family Sharing | 1.99 EUR |
| Medium | `com.PigLardLord.prestocv.tip.medium` | Tip medium | Consumable, no Family Sharing | 4.99 EUR |
| Large | `com.PigLardLord.prestocv.tip.large` | Tip large | Consumable, no Family Sharing | 9.99 EUR |

- **Price.** Each tip has one price set by hand, in Germany, the base storefront; App Store Connect sets the price of every other storefront from it. Some land lower than the base: the medium tip is 3.99 USD in the United States, 3.99 GBP in the United Kingdom and 3.00 CHF in Switzerland. A change of price or of the base storefront needs the maintainer's yes.
- **Availability.** The app's own storefronts, and the new storefronts Apple adds.
- **App Store localizations.** The nine of the listing below. The name is the tip's name in the app (`settings.tips.small`, `.medium`, `.large`); the description says it is a one-time tip that unlocks nothing.

| Localization | Small | Medium | Large | Description |
|---|---|---|---|---|
| en-US | Small tip | Medium tip | Large tip | A one-time tip. It unlocks nothing. |
| en-GB | Small tip | Medium tip | Large tip | A one-time tip. It unlocks nothing. |
| de-DE | Kleines Trinkgeld | Mittleres Trinkgeld | Großes Trinkgeld | Einmaliges Trinkgeld. Schaltet nichts frei. |
| it | Mancia piccola | Mancia media | Mancia grande | Una mancia una tantum. Non sblocca nulla. |
| es-ES | Propina pequeña | Propina mediana | Propina grande | Una propina única. No desbloquea nada. |
| es-MX | Propina pequeña | Propina mediana | Propina grande | Una propina única. No desbloquea nada. |
| fr-FR | Petit pourboire | Pourboire moyen | Gros pourboire | Un pourboire unique. Il ne débloque rien. |
| pt-PT | Gorjeta pequena | Gorjeta média | Gorjeta grande | Uma gorjeta única. Não desbloqueia nada. |
| pt-BR | Gorjeta pequena | Gorjeta média | Gorjeta grande | Uma gorjeta única. Não libera nada. |

### Review information of every tip

The screenshot is the tip jar with its three tips and their prices. The note, in English:

```text
A tip is an optional, one-time thank you to the developer. It unlocks nothing: no feature, content or service of the app depends on it, and the app works the same with or without one. The tip jar is in Settings > Support PrestoCV.
```

The notes for App Review above are those of version 1.1: they name the tip jar and say how to reach it ("Settings > Support PrestoCV"), and each description ends with a line on the tip jar.

## English (U.S.), en-US

### Name

```text
PrestoCV: CV & Resume Maker
```

### Subtitle

```text
Write your CV fast, privately
```

### Keywords

```text
builder,creator,curriculum,vitae,job,application,template,pdf,career,generator,offline,writer,work
```

### Promotional text

```text
Not sure where to start? Answer a few questions and your CV grows from your answers. Pick a template and export the PDF. No account, no ads.
```

### Description

```text
PrestoCV helps you write a clear CV or resume on your iPhone or iPad and send it as a PDF. There's no account to create, no subscription and no ads. Your CVs are saved on your device, and the app doesn't track you.

WAYS TO START
• Answer a few questions: the app asks one thing at a time about your jobs, studies and languages, and the CV grows from your answers. If you develop or test software, you also get ready phrases for a CV in English: tick the ones that are true for you and change them as you like.
• Paste or import a CV you already have: paste its text, choose a PDF, with text or scanned, from Files too, scan a printed copy with your camera, or choose the data archive you download from LinkedIn. PrestoCV puts each part in its place and shows what to check. Your CV is read on your device.
• Start from an example: sample CVs from different fields, with the name and contact details left blank for you to fill in.
• Start with a blank CV.

WRITE AND EDIT
• Sections for your summary, work experience, education, skills, languages, certifications, interests and online profiles.
• Language levels from A1 to C2, plus native.
• Keep several CVs, duplicate one to adapt it for another job, rename or delete them.
• Changes are saved on your device a moment after you stop typing, and when you leave the editor or the app. If one can't be saved, PrestoCV tells you and keeps it in the editor.
• On an iPad held sideways, if the window is wide enough, the page of your CV stands beside the form and follows what you write.

EXPORT TO PDF
• Choose a template, fonts and colors, with a preview of the PDF and its page count.
• "Send or save PDF" opens the share sheet: email it, message it or save it to Files.
• The headings follow the language your CV is written in. Write it in German and the PDF says "Berufserfahrung", even if the app is in English. You can also choose the language yourself.

FOR EVERYONE
• Available in English, German, French, Italian, Spanish (Spain and Latin America) and Portuguese (Portugal and Brazil).
• If you like PrestoCV, Settings has a tip jar: a one-time tip that unlocks nothing.

PRIVACY
No account, no ads, no tracking, no data collected. PrestoCV never sends your CVs anywhere on its own: a PDF leaves your device only when you share it.
```

### Screenshot captions

```text
Your CV, on your terms. | No account. No subscription. Your CV stays on your iPhone.
Write it your way. | A section for every part of your CV, saved as you type.
Already have a CV? | Paste its text or choose a PDF, then check what was read.
Start with a question. | Answer one thing at a time: your CV grows from your answers.
Look the part. | Choose a template, fonts and colors, and see the PDF first.
Ready to send. | A polished PDF, with headings in your CV's language.
```

### What's New

```text
With PrestoCV 1.2 you can make your CV by answering a few questions.

• Choose the CV's language and search for your job: the app asks one thing at a time and you answer in your own words. You can skip a question, change an answer or go on later.
• If you develop or test software, you get ready phrases for a CV in English: tick the ones that are true for you and fill in the missing details.
• "Proposed summary" brings your answers together. You decide whether to use it, and you can go back to the earlier text.
• Fixed: in long texts the last line could stay hidden while you wrote.
• Fixed: the name of a new CV now changes at the top as soon as you rename it.
```

## English (U.K.), en-GB

### Name

```text
PrestoCV: CV & Resume Maker
```

### Subtitle

```text
Write your CV fast, privately
```

### Keywords

```text
builder,creator,curriculum,vitae,job,application,template,pdf,career,generator,offline,writer,work
```

### Promotional text

```text
Not sure where to start? Answer a few questions and your CV grows from your answers. Pick a template and export the PDF. No account, no ads.
```

### Description

```text
PrestoCV helps you write a clear CV on your iPhone or iPad and send it as a PDF. There's no account to create, no subscription and no ads. Your CVs are saved on your device, and the app doesn't track you.

WAYS TO START
• Answer a few questions: the app asks one thing at a time about your jobs, studies and languages, and the CV grows from your answers. If you develop or test software, you also get ready phrases for a CV in English: tick the ones that are true for you and change them as you like.
• Paste or import a CV you already have: paste its text, choose a PDF, with text or scanned, from Files too, scan a printed copy with your camera, or choose the data archive you download from LinkedIn. PrestoCV puts each part in its place and shows what to check. Your CV is read on your device.
• Start from an example: sample CVs from different fields, with the name and contact details left blank for you to fill in.
• Start with a blank CV.

WRITE AND EDIT
• Sections for your summary, work experience, education, skills, languages, certifications, interests and online profiles.
• Language levels from A1 to C2, plus native.
• Keep several CVs, duplicate one to tailor it to another job, rename or delete them.
• Changes are saved on your device a moment after you stop typing, and when you leave the editor or the app. If one can't be saved, PrestoCV tells you and keeps it in the editor.
• On an iPad held sideways, if the window is wide enough, the page of your CV stands beside the form and follows what you write.

EXPORT TO PDF
• Choose a template, fonts and colours, with a preview of the PDF and its page count.
• "Send or save PDF" opens the share sheet: email it, message it or save it to Files.
• The headings follow the language your CV is written in. Write it in German and the PDF says "Berufserfahrung", even if the app is in English. You can also choose the language yourself.

FOR EVERYONE
• Available in English, German, French, Italian, Spanish (Spain and Latin America) and Portuguese (Portugal and Brazil).
• If you like PrestoCV, Settings has a tip jar: a one-time tip that unlocks nothing.

PRIVACY
No account, no ads, no tracking, no data collected. PrestoCV never sends your CVs anywhere on its own: a PDF leaves your device only when you share it.
```

### Screenshot captions

```text
Your CV, on your terms. | No account. No subscription. Your CV stays on your iPhone.
Write it your way. | A section for every part of your CV, saved as you type.
Already have a CV? | Paste its text or choose a PDF, then check what was read.
Start with a question. | Answer one thing at a time: your CV grows from your answers.
Look the part. | Choose a template, fonts and colours, and see the PDF first.
Ready to send. | A polished PDF, with headings in your CV's language.
```

### What's New

```text
With PrestoCV 1.2 you can make your CV by answering a few questions.

• Choose the CV's language and search for your job: the app asks one thing at a time and you answer in your own words. You can skip a question, change an answer or carry on later.
• If you develop or test software, you get ready phrases for a CV in English: tick the ones that are true for you and fill in the missing details.
• "Proposed summary" brings your answers together. You decide whether to use it, and you can go back to the earlier text.
• Fixed: in long texts the last line could stay hidden while you wrote.
• Fixed: the name of a new CV now changes at the top as soon as you rename it.
```

## German, de-DE

### Name

```text
PrestoCV: Lebenslauf erstellen
```

### Subtitle

```text
CV schreiben – schnell, privat
```

### Keywords

```text
Bewerbung,Vorlage,Muster,Beispiel,Curriculum,Vitae,Job,Karriere,PDF,Generator,Ausbildung,Offline
```

### Promotional text

```text
Sie wissen nicht, wo Sie anfangen sollen? Beantworten Sie einige Fragen, daraus entsteht Ihr Lebenslauf. Vorlage wählen, PDF exportieren. Ohne Konto, ohne Werbung.
```

### Description

```text
Mit PrestoCV schreiben Sie Ihren Lebenslauf auf dem iPhone oder iPad und verschicken ihn als PDF. Sie brauchen kein Konto und kein Abo, und es gibt keine Werbung. Ihre Lebensläufe bleiben auf Ihrem Gerät – ganz ohne Tracking.

SO FANGEN SIE AN
• Einige Fragen beantworten: Die App fragt nacheinander nach Ihren Stellen, Ihrer Ausbildung und Ihren Sprachen, und der Lebenslauf entsteht aus Ihren Antworten.
• Einen vorhandenen Lebenslauf einfügen oder importieren: Fügen Sie seinen Text ein, wählen Sie ein PDF mit Text oder ein eingescanntes PDF, auch aus der Dateien-App, scannen Sie einen Ausdruck mit der Kamera oder wählen Sie das Datenarchiv, das Sie bei LinkedIn herunterladen. PrestoCV bringt jeden Teil an seinen Platz und zeigt, was Sie prüfen sollten. Ihr Lebenslauf wird auf Ihrem Gerät gelesen.
• Mit einem Beispiel beginnen: Beispiel-Lebensläufe aus verschiedenen Bereichen. Name und Kontaktdaten sind leer, damit Sie Ihre eigenen eintragen.
• Mit einem leeren Lebenslauf beginnen.

SCHREIBEN UND BEARBEITEN
• Abschnitte für Kurzprofil, Berufserfahrung, Ausbildung, Fähigkeiten, Sprachen, Zertifikate, Interessen und Online-Profile.
• Sprachniveaus von A1 bis C2 sowie Muttersprache.
• Mehrere Lebensläufe verwalten, einen duplizieren, um ihn an eine andere Stelle anzupassen, umbenennen oder löschen.
• Änderungen werden einen Moment nach dem Tippen auf Ihrem Gerät gespeichert, außerdem beim Verlassen des Editors oder der App. Lässt sich eine Änderung nicht speichern, meldet PrestoCV das und behält sie im Editor.
• Halten Sie das iPad quer und ist das Fenster breit genug, steht die Seite Ihres Lebenslaufs neben dem Formular und folgt dem, was Sie schreiben.

ALS PDF EXPORTIEREN
• Vorlage, Schriften und Farben wählen, mit PDF-Vorschau und Seitenzahl.
• „PDF senden oder speichern“ öffnet das Teilen-Menü: per Mail oder Nachricht verschicken oder in der Dateien-App sichern.
• Die Überschriften folgen der Sprache, in der Ihr Lebenslauf geschrieben ist. Schreiben Sie ihn auf Englisch, steht im PDF „Work experience“, auch wenn die App auf Deutsch ist. Die Sprache können Sie auch selbst wählen.

FÜR ALLE
• Verfügbar auf Deutsch, Englisch, Französisch, Italienisch, Spanisch (Spanien und Lateinamerika) und Portugiesisch (Portugal und Brasilien).
• Wenn Ihnen PrestoCV gefällt: In den Einstellungen gibt es die Möglichkeit, ein einmaliges Trinkgeld zu geben, das nichts freischaltet.

DATENSCHUTZ
Kein Konto, keine Werbung, kein Tracking, keine Datenerhebung. PrestoCV sendet Ihre Lebensläufe nie von sich aus irgendwohin: Ein PDF verlässt Ihr Gerät nur, wenn Sie es teilen.
```

### Screenshot captions

```text
Ihr Lebenslauf. Nur Ihrer. | Kein Konto, kein Abo. Ihr Lebenslauf bleibt auf Ihrem iPhone.
Schreiben, wie Sie wollen. | Ein Abschnitt für jeden Teil, beim Tippen gespeichert.
Schon einen Lebenslauf? | Text einfügen oder PDF wählen, dann prüfen, was gelesen wurde.
Mit einer Frage beginnen. | Eins nach dem anderen: Aus Ihren Antworten entsteht der Lebenslauf.
Ein starker Auftritt. | Vorlage, Schriften und Farben wählen, vorab das PDF sehen.
Bereit zum Versenden. | Ein sauberes PDF, mit Überschriften in der Sprache des Lebenslaufs.
```

### What's New

```text
Mit PrestoCV 1.2 entsteht Ihr Lebenslauf aus Ihren Antworten auf einige Fragen.

• Wählen Sie die Sprache des Lebenslaufs und suchen Sie Ihren Beruf: Die App stellt eine Frage nach der anderen, und Sie antworten mit eigenen Worten. Sie können eine Frage überspringen, eine Antwort ändern oder später weitermachen.
• „Vorgeschlagenes Kurzprofil“ fasst Ihre Antworten zu einem Profil zusammen. Sie entscheiden, ob Sie es übernehmen, und können zum früheren Text zurück.
• Behoben: Bei langen Texten war die letzte Zeile beim Schreiben manchmal nicht zu sehen.
• Behoben: Der Name eines neuen Lebenslaufs ändert sich oben jetzt sofort, wenn Sie ihn umbenennen.
```

## Italian, it

### Name

```text
PrestoCV: Crea il tuo CV
```

### Subtitle

```text
Curriculum veloce e riservato
```

### Keywords

```text
vitae,lavoro,candidatura,modello,esempio,pdf,carriera,compilare,generatore,impiego,offline,scrivere
```

### Promotional text

```text
Non sai da dove iniziare? Rispondi a qualche domanda e il CV nasce dalle tue risposte. Scegli un modello ed esporta il PDF. Niente account, niente pubblicità.
```

### Description

```text
PrestoCV ti aiuta a scrivere il tuo curriculum su iPhone o iPad e a inviarlo in PDF. Non devi creare un account e non ci sono abbonamenti né pubblicità. I tuoi CV restano sul tuo dispositivo e l’app non ti traccia.

COME INIZIARE
• Rispondi a qualche domanda: l’app chiede una cosa alla volta su lavori, studi e lingue, e il CV nasce dalle tue risposte. Per 16 mestieri, dal magazziniere all’infermiere, trovi anche frasi pronte per il CV in italiano: spunti quelle vere per te e le cambi come vuoi.
• Incolla o importa un CV che hai già: incolla il testo, scegli un PDF con testo o scansionato, anche da File, scansiona una copia stampata con la fotocamera oppure scegli l’archivio dati che scarichi da LinkedIn. PrestoCV mette ogni parte al suo posto e ti mostra cosa controllare. Il CV viene letto sul tuo dispositivo.
• Parti da un esempio: CV di esempio in ambiti diversi, con nome e contatti lasciati vuoti, da completare con i tuoi.
• Parti da un CV vuoto.

SCRIVI E MODIFICA
• Sezioni per profilo professionale, esperienza lavorativa, formazione, competenze, lingue, certificazioni, interessi e profili online.
• Livelli di lingua da A1 a C2, più madrelingua.
• Tieni più CV, duplicane uno per adattarlo a un’altra offerta di lavoro, rinominali o eliminali.
• Le modifiche vengono salvate sul tuo dispositivo un attimo dopo che smetti di scrivere, e quando esci dall’editor o dall’app. Se una modifica non si può salvare, PrestoCV te lo dice e la tiene nell’editor.
• Con l’iPad in orizzontale, se la finestra è abbastanza larga, la pagina del CV sta accanto al modulo e segue quello che scrivi.

ESPORTA IN PDF
• Scegli modello, caratteri e colori, con l’anteprima del PDF e il numero di pagine.
• «Invia o salva il PDF» apre il menu di condivisione: mandalo via email o per messaggio, oppure salvalo in File.
• I titoli seguono la lingua in cui è scritto il CV. Se lo scrivi in inglese, nel PDF trovi «Work experience», anche con l’app in italiano. Puoi anche scegliere la lingua tu.

PER TUTTI
• Disponibile in italiano, inglese, tedesco, francese, spagnolo (Spagna e America Latina) e portoghese (Portogallo e Brasile).
• Se PrestoCV ti piace, nelle Impostazioni trovi una mancia una tantum che non sblocca nulla.

PRIVACY
Nessun account, nessuna pubblicità, nessun tracciamento, nessun dato raccolto. PrestoCV non invia mai di sua iniziativa i tuoi CV: un PDF lascia il dispositivo solo quando lo condividi tu.
```

### Screenshot captions

```text
Il tuo CV, solo tuo. | Nessun account, nessun abbonamento. Resta sul tuo iPhone.
Scrivilo a modo tuo. | Una sezione per ogni parte, salvata mentre scrivi.
Hai già un CV? | Incolla il testo o scegli un PDF, poi controlla cosa è stato letto.
Parti da una domanda. | Rispondi una cosa alla volta: il CV nasce dalle tue risposte.
Fai bella figura. | Scegli modello, caratteri e colori e guarda prima il PDF.
Pronto da inviare. | Un PDF curato, con i titoli nella lingua del tuo CV.
```

### What's New

```text
Con PrestoCV 1.2 puoi creare il CV rispondendo a qualche domanda.

• Scegli la lingua del CV e cerca il tuo mestiere: l’app chiede una cosa alla volta e tu rispondi con parole tue. Puoi saltare una domanda, cambiare una risposta o riprendere più tardi.
• Per 16 mestieri trovi frasi pronte per il CV in italiano: spunta quelle vere per te e completa quelle a cui manca un dato.
• «Profilo proposto» unisce le tue risposte in un profilo. Decidi tu se usarlo, e puoi tornare al testo di prima.
• Corretto: nei testi lunghi l’ultima riga poteva non vedersi mentre scrivevi.
• Corretto: il nome di un CV nuovo ora cambia subito in alto quando lo rinomini.
```

## Spanish (Spain), es-ES

### Name

```text
PrestoCV: Crea tu currículum
```

### Subtitle

```text
Tu CV, rápido y en privado
```

### Keywords

```text
vitae,empleo,trabajo,plantilla,modelo,ejemplo,pdf,hacer,generador,carrera,candidatura,offline
```

### Promotional text

```text
¿No sabes por dónde empezar? Responde a unas preguntas y el CV se va formando con tus respuestas. Elige una plantilla y exporta el PDF. Sin cuenta ni anuncios.
```

### Description

```text
PrestoCV te ayuda a redactar un currículum claro en tu iPhone o iPad y a enviarlo en PDF. No hay que crear una cuenta, no hay suscripción y no hay anuncios. Tus CV se guardan en tu dispositivo y la app no te rastrea.

CÓMO EMPEZAR
• Responde a unas preguntas: la app pregunta una cosa cada vez sobre tus trabajos, estudios e idiomas, y el CV se va formando con tus respuestas.
• Pega o importa un CV que ya tengas: pega su texto, elige un PDF con texto o escaneado, también desde Archivos, escanea una copia impresa con la cámara o elige el archivo de datos que descargas de LinkedIn. PrestoCV coloca cada parte en su sitio y te muestra qué revisar. Tu CV se lee en tu dispositivo.
• Empieza con un ejemplo: CV de ejemplo de distintos ámbitos, con el nombre y los datos de contacto en blanco para que pongas los tuyos.
• Empieza con un CV en blanco.

ESCRIBE Y EDITA
• Secciones para tu resumen, experiencia laboral, formación, habilidades, idiomas, certificaciones, intereses y perfiles en línea.
• Niveles de idioma de A1 a C2, además de lengua materna.
• Guarda varios CV, duplica uno para adaptarlo a otra oferta de trabajo, cámbiales el nombre o elimínalos.
• Los cambios se guardan en tu dispositivo un momento después de que dejes de escribir, y al salir del editor o de la app. Si no se puede guardar uno, PrestoCV te lo avisa y lo mantiene en el editor.
• Con el iPad en horizontal, si la ventana es lo bastante ancha, la página de tu CV aparece junto al formulario y sigue lo que escribes.

EXPORTA A PDF
• Elige plantilla, fuentes y colores, con vista previa del PDF y su número de páginas.
• «Enviar o guardar PDF» abre el menú de compartir: envíalo por correo o mensaje, o guárdalo en Archivos.
• Los títulos siguen el idioma en que está escrito tu CV. Si lo escribes en alemán, el PDF dice «Berufserfahrung», aunque la app esté en español. También puedes elegir tú el idioma.

PARA TODOS
• Disponible en español (España y Latinoamérica), inglés, alemán, francés, italiano y portugués (Portugal y Brasil).
• Si te gusta PrestoCV, en Ajustes hay una propina única que no desbloquea nada.

PRIVACIDAD
Sin cuenta, sin anuncios, sin rastreo, sin datos recopilados. PrestoCV nunca envía tus CV a ningún sitio por su cuenta: un PDF solo sale de tu dispositivo cuando lo compartes.
```

### Screenshot captions

```text
Tu CV, a tu manera. | Sin cuenta ni suscripción. Tu CV se queda en tu iPhone.
Escríbelo a tu modo. | Una sección para cada parte, guardada mientras escribes.
¿Ya tienes un CV? | Pega su texto o elige un PDF y revisa lo que se ha leído.
Empieza con una pregunta. | Responde paso a paso: el CV se va formando con tus respuestas.
Con buena presencia. | Elige plantilla, fuentes y colores y mira antes el PDF.
Listo para enviar. | Un PDF cuidado, con los títulos en el idioma de tu CV.
```

### What's New

```text
Con PrestoCV 1.2 puedes crear tu CV respondiendo a unas preguntas.

• Elige el idioma del CV y busca tu oficio: la app pregunta una cosa cada vez y tú respondes con tus palabras. Puedes saltarte una pregunta, cambiar una respuesta o seguir más tarde.
• «Perfil propuesto» reúne tus respuestas en un perfil. Tú decides si lo usas, y puedes volver al texto anterior.
• Los textos de la app están ahora en español de España.
• Corregido: en los textos largos, la última línea podía quedar oculta mientras escribías.
• Corregido: el nombre de un CV nuevo cambia arriba en cuanto le pones otro.
```

## Spanish (Mexico), es-MX

### Name

```text
PrestoCV: Crea tu currículum
```

### Subtitle

```text
Tu CV, rápido y en privado
```

### Keywords

```text
vitae,empleo,trabajo,plantilla,formato,ejemplo,pdf,hacer,solicitud,hoja de vida,generador,vacante
```

### Promotional text

```text
¿No sabes por dónde empezar? Responde unas preguntas y tu CV se arma con tus respuestas. Elige una plantilla y exporta el PDF. Sin cuenta ni anuncios.
```

### Description

```text
PrestoCV te ayuda a redactar tu hoja de vida (CV) en tu iPhone o iPad y a enviarla en PDF. No hay que crear una cuenta, no hay suscripción y no hay anuncios. Tus CV se guardan en tu dispositivo y la app no te rastrea.

CÓMO EMPEZAR
• Responde unas preguntas: la app pregunta una cosa a la vez sobre tus trabajos, estudios e idiomas, y el CV se arma con tus respuestas.
• Pega o importa un CV que ya tengas: pega su texto, elige un PDF con texto o escaneado, también desde Archivos, escanea una copia impresa con la cámara o elige el archivo de datos que descargas de LinkedIn. PrestoCV coloca cada parte en su sitio y te muestra qué revisar. Tu CV se lee en tu dispositivo.
• Empieza con un ejemplo: CV de ejemplo de distintos ámbitos, con el nombre y los datos de contacto en blanco para que pongas los tuyos.
• Empieza con un CV en blanco.

ESCRIBE Y EDITA
• Secciones para tu resumen, experiencia laboral, formación, habilidades, idiomas, certificaciones, intereses y perfiles en línea.
• Niveles de idioma de A1 a C2, además de lengua materna.
• Guarda varios CV, duplica uno para adaptarlo a otra vacante, cámbiales el nombre o elimínalos.
• Los cambios se guardan en tu dispositivo un momento después de que dejes de escribir, y al salir del editor o de la app. Si no se puede guardar uno, PrestoCV te lo avisa y lo mantiene en el editor.
• Con el iPad en horizontal, si la ventana es lo suficientemente ancha, la página de tu CV aparece junto al formulario y va siguiendo lo que escribes.

EXPORTA A PDF
• Elige plantilla, fuentes y colores, con vista previa del PDF y su número de páginas.
• «Enviar o guardar PDF» abre el menú de compartir: envíalo por correo o mensaje, o guárdalo en Archivos.
• Los títulos siguen el idioma en que está escrito tu CV. Si lo escribes en alemán, el PDF dice «Berufserfahrung», aunque la app esté en español. También puedes elegir tú el idioma.

PARA TODOS
• Disponible en español (Latinoamérica y España), inglés, alemán, francés, italiano y portugués (Portugal y Brasil).
• Si te gusta PrestoCV, en Ajustes hay una propina única que no desbloquea nada.

PRIVACIDAD
Sin cuenta, sin anuncios, sin rastreo, sin datos recopilados. PrestoCV nunca envía tus CV a ningún sitio por su cuenta: un PDF solo sale de tu dispositivo cuando lo compartes.
```

### Screenshot captions

```text
Tu CV, a tu manera. | Sin cuenta ni suscripción. Tu CV se queda en tu iPhone.
Escríbelo a tu modo. | Una sección para cada parte, guardada mientras escribes.
¿Ya tienes un CV? | Pega su texto o elige un PDF y revisa lo que se ha leído.
Empieza con una pregunta. | Responde paso a paso: tu CV se arma con tus respuestas.
Cuida tu imagen. | Elige plantilla, fuentes y colores y ve primero el PDF.
Listo para enviar. | Un PDF bien cuidado, con los títulos en el idioma de tu CV.
```

### What's New

```text
Con PrestoCV 1.2 puedes crear tu CV respondiendo unas preguntas.

• Elige el idioma del CV y busca tu oficio: la app pregunta una cosa a la vez y tú respondes con tus palabras. Puedes omitir una pregunta, cambiar una respuesta o seguir más tarde.
• «Perfil propuesto» reúne tus respuestas en un perfil. Tú decides si lo usas, y puedes volver al texto anterior.
• Corregido: en los textos largos, la última línea podía quedar oculta mientras escribías.
• Corregido: el nombre de un CV nuevo cambia arriba en cuanto le pones otro.
```

## French, fr-FR

### Name

```text
PrestoCV : Créez votre CV
```

### Subtitle

```text
Rapide, privé et sans compte
```

### Keywords

```text
curriculum,vitae,créer,faire,modèle,exemple,emploi,travail,candidature,pdf,stage,rédiger
```

### Promotional text

```text
Vous ne savez pas par où commencer ? Répondez à quelques questions, le CV se construit avec vos réponses. Choisissez un modèle, exportez le PDF. Sans compte ni publicité.
```

### Description

```text
PrestoCV vous aide à rédiger un CV clair sur votre iPhone ou iPad et à l’envoyer en PDF. Il n’y a pas de compte à créer, ni abonnement, ni publicité. Vos CV restent sur votre appareil et l’app ne vous suit pas.

POUR COMMENCER
• Répondez à quelques questions : l’app pose une question à la fois sur vos emplois, vos études et vos langues, et le CV se construit avec vos réponses.
• Collez ou importez un CV que vous avez déjà : collez son texte, choisissez un PDF avec du texte ou scanné, y compris depuis Fichiers, numérisez une copie imprimée avec l’appareil photo ou choisissez l’archive de données que vous téléchargez depuis LinkedIn. PrestoCV place chaque partie au bon endroit et vous montre ce qu’il faut vérifier. Votre CV est lu sur votre appareil.
• Partez d’un exemple : des CV d’exemple dans différents domaines, avec le nom et les coordonnées laissés vides pour que vous mettiez les vôtres.
• Partez d’un CV vierge.

RÉDIGEZ ET MODIFIEZ
• Des sections pour votre résumé, votre expérience professionnelle, votre formation, vos compétences, vos langues, vos certifications, vos centres d’intérêt et vos profils en ligne.
• Niveaux de langue de A1 à C2, plus langue maternelle.
• Gardez plusieurs CV, dupliquez-en un pour l’adapter à une autre offre d’emploi, renommez-les ou supprimez-les.
• Les modifications sont enregistrées sur votre appareil un instant après que vous avez arrêté de taper, et quand vous quittez l’éditeur ou l’app. Si l’une d’elles ne peut pas être enregistrée, PrestoCV vous le dit et la garde dans l’éditeur.
• Avec l’iPad à l’horizontale, si la fenêtre est assez large, la page de votre CV se tient à côté du formulaire et suit ce que vous écrivez.

EXPORTEZ EN PDF
• Choisissez un modèle, des polices et des couleurs, avec l’aperçu du PDF et son nombre de pages.
• « Envoyer ou enregistrer le PDF » ouvre la feuille de partage : envoyez-le par e-mail ou par message, ou enregistrez-le dans Fichiers.
• Les titres suivent la langue dans laquelle votre CV est écrit. Rédigez-le en allemand et le PDF indique « Berufserfahrung », même si l’app est en français. Vous pouvez aussi choisir la langue vous-même.

POUR TOUS
• Disponible en français, anglais, allemand, italien, espagnol (Espagne et Amérique latine) et portugais (Portugal et Brésil).
• Si PrestoCV vous plaît, les Réglages proposent un pourboire unique qui ne débloque rien.

CONFIDENTIALITÉ
Pas de compte, pas de publicité, pas de suivi, aucune donnée collectée. PrestoCV n’envoie jamais vos CV de lui-même : un PDF ne quitte votre appareil que lorsque vous le partagez.
```

### Screenshot captions

```text
Votre CV, à votre façon. | Sans compte ni abonnement. Votre CV reste sur votre iPhone.
Écrivez-le à votre manière. | Une section pour chaque partie, enregistrée pendant que vous tapez.
Déjà un CV ? | Collez son texte ou choisissez un PDF, puis vérifiez ce qui a été lu.
Partez d’une question. | Répondez étape par étape : le CV se construit avec vos réponses.
Soignez votre image. | Choisissez modèle, polices et couleurs, et voyez d’abord le PDF.
Prêt à envoyer. | Un PDF soigné, avec des titres dans la langue de votre CV.
```

### What's New

```text
Avec PrestoCV 1.2, vous pouvez créer votre CV en répondant à quelques questions.

• Choisissez la langue du CV et cherchez votre métier : l’app pose une question à la fois et vous répondez avec vos mots. Vous pouvez passer une question, modifier une réponse ou reprendre plus tard.
• « Profil proposé » réunit vos réponses en un profil. Vous décidez de l’utiliser ou non, et vous pouvez revenir au texte d’avant.
• Corrigé : dans les textes longs, la dernière ligne pouvait rester cachée pendant la saisie.
• Corrigé : le nom d’un nouveau CV change en haut dès que vous le renommez.
```

## Portuguese (Portugal), pt-PT

### Name

```text
PrestoCV: Crie o seu currículo
```

### Subtitle

```text
CV rápido, privado, sem conta
```

### Keywords

```text
curriculum,vitae,emprego,trabalho,modelo,exemplo,pdf,candidatura,carreira,criar,fazer,estágio
```

### Promotional text

```text
Não sabe por onde começar? Responda a algumas perguntas e o CV nasce das suas respostas. Escolha um modelo e exporte o PDF. Sem conta e sem anúncios.
```

### Description

```text
O PrestoCV ajuda a escrever um CV claro no iPhone ou no iPad e a enviá-lo em PDF. Não é preciso criar conta, não há subscrição nem anúncios. Os seus CV ficam guardados no dispositivo e a app não o rastreia.

COMO COMEÇAR
• Responda a algumas perguntas: a app pergunta uma coisa de cada vez sobre os seus empregos, estudos e idiomas, e o CV nasce das suas respostas.
• Cole ou importe um CV que já tenha: cole o texto, escolha um PDF com texto ou digitalizado, também a partir da app Ficheiros, digitalize uma cópia impressa com a câmara ou escolha o ficheiro de dados que descarrega do LinkedIn. O PrestoCV coloca cada parte no seu lugar e mostra o que deve verificar. O CV é lido no seu dispositivo.
• Comece por um exemplo: CV de exemplo de várias áreas, com o nome e os contactos em branco para preencher com os seus.
• Comece com um CV em branco.

ESCREVA E EDITE
• Secções para o resumo, a experiência profissional, a formação, as competências, os idiomas, as certificações, os interesses e os perfis online.
• Níveis de idioma de A1 a C2, e ainda língua materna.
• Guarde vários CV, duplique um para o adaptar a outra oferta de emprego, mude-lhes o nome ou elimine-os.
• As alterações ficam guardadas no dispositivo um instante depois de parar de escrever e ao sair do editor ou da app. Se uma não puder ser guardada, o PrestoCV avisa e mantém-na no editor.
• Com o iPad na horizontal, se a janela for suficientemente larga, a página do CV fica ao lado do formulário e acompanha o que escreve.

EXPORTE PARA PDF
• Escolha o modelo, os tipos de letra e as cores, com pré-visualização do PDF e o número de páginas.
• O botão de enviar ou guardar o PDF abre o menu de partilha: envie-o por e-mail ou mensagem, ou guarde-o em Ficheiros.
• Os títulos seguem o idioma em que o CV está escrito. Se o escrever em alemão, o PDF diz «Berufserfahrung», mesmo com a app em português. Também pode escolher o idioma.

PARA TODOS
• Disponível em português (Portugal e Brasil), inglês, alemão, francês, italiano e espanhol (Espanha e América Latina).
• Se gostar do PrestoCV, nas definições da app há uma gorjeta única que não desbloqueia nada.

PRIVACIDADE
Sem conta, sem anúncios, sem rastreio, sem dados recolhidos. O PrestoCV nunca envia os seus CV por iniciativa própria: um PDF só sai do dispositivo quando o partilha.
```

### Screenshot captions

```text
O seu CV, só seu. | Sem conta nem subscrição. O CV fica guardado no seu iPhone.
Escreva à sua maneira. | Uma secção para cada parte, guardada enquanto escreve.
Já tem um CV? | Cole o texto ou escolha um PDF e verifique o que foi lido.
Comece por uma pergunta. | Responda passo a passo: o CV nasce das suas respostas.
Cause boa impressão. | Escolha modelo, letras e cores e veja primeiro o PDF.
Pronto a enviar. | Um PDF cuidado, com os títulos no idioma do seu CV.
```

### What's New

```text
Com o PrestoCV 1.2 pode criar o CV ao responder a algumas perguntas.

• Escolha o idioma do CV e procure a sua profissão: a app pergunta uma coisa de cada vez e pode responder por palavras suas. Pode saltar uma pergunta, alterar uma resposta ou continuar mais tarde.
• «Perfil proposto» reúne as suas respostas num perfil. A decisão de o usar é sua, e pode voltar ao texto anterior.
• Os textos da app estão agora em português de Portugal.
• Corrigido: nos textos longos, a última linha podia ficar escondida durante a escrita.
• Corrigido: o nome de um CV novo muda logo no topo quando lhe dá outro.
```

## Portuguese (Brazil), pt-BR

### Name

```text
PrestoCV: Crie seu currículo
```

### Subtitle

```text
CV rápido, privado, sem conta
```

### Keywords

```text
curriculum,vitae,emprego,trabalho,modelo,exemplo,pdf,vaga,criar,fazer,gerador,estágio,carreira
```

### Promotional text

```text
Não sabe por onde começar? Responda a algumas perguntas e o CV nasce das suas respostas. Escolha um modelo e exporte o PDF. Sem conta e sem anúncios.
```

### Description

```text
O PrestoCV ajuda você a escrever um currículo claro no iPhone ou no iPad e a enviá-lo em PDF. Não precisa criar conta, não há assinatura e não há anúncios. Seus CVs ficam salvos no seu aparelho e o app não rastreia você.

COMO COMEÇAR
• Responda a algumas perguntas: o app pergunta uma coisa de cada vez sobre seus empregos, estudos e idiomas, e o CV nasce das suas respostas.
• Cole ou importe um CV que você já tem: cole o texto, escolha um PDF com texto ou digitalizado, também do app Arquivos, digitalize uma cópia impressa com a câmera ou escolha o arquivo de dados que você baixa do LinkedIn. O PrestoCV coloca cada parte no lugar certo e mostra o que conferir. Seu CV é lido no seu aparelho.
• Comece por um exemplo: CVs de exemplo de várias áreas, com nome e contatos em branco para você preencher com os seus.
• Comece com um CV em branco.

ESCREVA E EDITE
• Seções para resumo, experiência profissional, formação, habilidades, idiomas, certificações, interesses e perfis on-line.
• Níveis de idioma de A1 a C2, além de nativo.
• Guarde vários CVs, duplique um para adaptá-lo a outra vaga, renomeie ou exclua.
• As alterações são salvas no seu aparelho um instante depois que você para de digitar, e ao sair do editor ou do app. Se alguma não puder ser salva, o PrestoCV avisa e mantém a alteração no editor.
• Com o iPad na horizontal, se a janela for larga o bastante, a página do seu CV fica ao lado do formulário e acompanha o que você escreve.

EXPORTE EM PDF
• Escolha modelo, fontes e cores, com prévia do PDF e o número de páginas.
• «Enviar ou salvar PDF» abre a folha de compartilhamento: envie por e-mail ou mensagem, ou salve em Arquivos.
• Os títulos seguem o idioma em que seu CV está escrito. Escreva em alemão e o PDF diz «Berufserfahrung», mesmo com o app em português. Você também pode escolher o idioma.

PARA TODOS
• Disponível em português (Brasil e Portugal), inglês, alemão, francês, italiano e espanhol (América Latina e Espanha).
• Se você gosta do PrestoCV, em Ajustes há uma gorjeta única que não desbloqueia nada.

PRIVACIDADE
Sem conta, sem anúncios, sem rastreamento, sem dados coletados. O PrestoCV nunca envia seus CVs por conta própria: um PDF só sai do seu aparelho quando você o compartilha.
```

### Screenshot captions

```text
Seu CV, do seu jeito. | Sem conta nem assinatura. Seu CV fica no seu iPhone.
Escreva à vontade. | Uma seção para cada parte, salva enquanto você digita.
Já tem um CV? | Cole o texto ou escolha um PDF e confira o que foi lido.
Comece por uma pergunta. | Responda passo a passo: o CV nasce das suas respostas.
Capriche na imagem. | Escolha modelo, fontes e cores e veja o PDF antes.
Pronto para enviar. | Um PDF caprichado, com títulos no idioma do seu CV.
```

### What's New

```text
Com o PrestoCV 1.2 você pode criar seu CV respondendo a algumas perguntas.

• Escolha o idioma do CV e busque a sua profissão: o app pergunta uma coisa de cada vez e você responde com suas palavras. Dá para pular uma pergunta, mudar uma resposta ou continuar depois.
• «Perfil proposto» reúne suas respostas em um perfil. Você decide se quer usar e pode voltar ao texto anterior.
• Corrigido: em textos longos, a última linha podia ficar escondida enquanto você escrevia.
• Corrigido: o nome de um CV novo agora muda no topo assim que você o renomeia.
```
