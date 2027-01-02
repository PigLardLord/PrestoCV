# The import's synthetic corpus

The fixtures of the import's contract table ([ADR 0027](../../../docs/architecture/adr/0027-import-a-cv-from-its-text-with-rules.md)),
read by `ContractTableTests` in `PrestoCVImportingTests` and, for the PDFs, by the PDFKit reader's contract test.

**Every person, employer, address and number here is invented. No real CV is ever committed**, not even anonymised.

- E-mail addresses use the reserved domains `example.com`, `example.org` and `example.net` (RFC 2606).
- Phone numbers: the United Kingdom's range for fiction (`07700 900xxx`), France's (`01 99 00 xx xx`, `06 39 98 xx xx`), and
  elsewhere numbers filled with zeros in the country's format (`+39 333 000 0101`, `+49 170 0000101`).
- Employers are named "Esempio", "Beispiel", "Ejemplo", "Exemple", "Exemplo", "Example" or "Acme". Places and schools may
  be real: they are not personal data.

## What is here

- **Twelve people, two per language** (en, it, de, es, fr, pt), in `<language>-<name>/`, each in several forms:
  - `chat.txt`: a chat assistant's Markdown answer, with its opening and closing sentences, icons and a table;
  - `word.txt`: text copied from a Word document;
  - `latex.txt`: text copied from a LaTeX CV, with ligatures, icon glyphs and a word hyphenated at a line's end;
  - `europass.txt`: the Italian "formato europeo" copied from its Word table (the Italian people);
  - `lebenslauf.txt`: the German tabular Lebenslauf copied from its Word table (the German people);
  - `linkedin.pdf`: LinkedIn's "Save to PDF", with its sidebar (one person per language);
  - `wordpdf.pdf`: a one-column CV from a word processor (the other person per language);
  - `railpdf.pdf`: the headings right-aligned in a narrow column, each beside the first line of its section (the other
    person per language);
  - `lebenslaufpdf.pdf` and `europasspdf.pdf`: the tabular forms as PDFs.

  A PDF comes with `*.layout.json`: the words and boxes a PDF reader sees, which the Linux tests read.
- **`traps/`**: hand-written CVs in other styles, each with the trap it sets: references with their contacts, levels
  drawn as bars, "seit 2019" and a signature, the consent to data processing, an employer before the role, the one-line
  headers of a US résumé, LinkedIn's PDF copied as text with its sidebar first, labelled personal details, an entry
  with two place lines, the notes after a language's level, a surname given by label, a course on data protection, the native level on the line under its language, languages
  outside the vocabulary told by their level, certifications with a link and a description, one with commas, beside
  titles that hold an address or a sentence.
- **`twocolumn/`**: six CVs (one per language) laid out in two columns and pasted side by side, a line holding a piece of
  each column (#660); each is read column after column. Their sidebars wrap long items, so the table's floor for the form
  is lower: a wrapped item reads as in a text broken at a narrow width.
- **`scan/scan.pdf`**: a PDF with no text layer and no letter: a grey page with dark bars where lines of text would
  stand. Unlike the blank sheet of `scans/`, whose page has no ink and never reaches the recognizer, its page is
  recognised, and no word is found on it.
- **`scans/`**: scans of invented CVs (#167), PDFs whose pages are images with no text layer: each page of a fixture PDF
  above, one person per language and a Europass, drawn at 150 dots per inch in shades of grey and saved as a JPEG, as a
  scanner or a phone saves one. Beside them, a blurred copy of the Italian one and a blank sheet, and the scans of the
  section headings (#678): the rail CVs, whose headings stand in a narrow column beside their sections, as a flatbed
  scanner takes them (a light blur and skew) and as a phone does (200 dots per inch, light that falls off, grain), one
  of them with its last section alone on a second page; one-column CVs and a LinkedIn sidebar whose headings a
  recognizer's line heights do not tell from the line above; as a guard, the English CV in one column, which is
  read whole either way; two CVs scanned on grey paper (`de-jonas-paper`, `fr-camille-paper`, #687), where the
  recognizer gave a line a box much taller than its text, reaching into the line above or below; and the Italian rail
  CV on grey paper (`it-marco-rail-paper`, #688), where it read no word of the heading over the jobs.
  `scans/index.json` lists each with what it must give: the fields of the PDF it was drawn from (`cv`); a reading
  without failure (`read`); or `noText`. The blurred copy is a degraded scan, whose words partly come out wrong: it
  checks that such a scan still imports, as a scan is never refused for how sure the recognizer is of its words (#677),
  into a CV with a name and nothing invented, every value in the words the recognizer read; its fields are not
  compared with the PDF's. `ScanCorpus` in
  `PrestoCVImportingTestSupport` holds these outcomes and that check, for the Linux tests and the Vision contract test
  alike. A scan comes with
  `*.layout.json`, what Apple's text recognition (Vision) read from it, each word with how sure it was (`c`) and the
  number of the line it read it in (`l`): the Linux tests read it, and the Vision adapter's contract test reads the PDFs.
- **`own-pdfs/`**: the app's own PDFs (#983): one invented person per heading language, printed by the app in each bundled
  design, as the words and boxes PDFKit reads in them, and the fields each person's CV holds. A PDF someone exported
  must come back whole, so `OwnPDFTests` compares every field. The skills and interests of Compact and Minimal, set
  apart by space alone, still come back as one text for each line, in a field or as text not imported: a known issue there.
- **`archives/`**: LinkedIn's data archives (#166), ZIPs of LinkedIn's CSV files: `archive-linkedin.zip`, the six files
  the import reads of Emily Carter (`en-emily`) and a file it never reads, each deflated as LinkedIn's are; a ZIP with
  none of LinkedIn's files (`archive-foreign.zip`); and the first half of the first (`archive-damaged.zip`), as a
  download cut short. `LinkedInArchiveCorpusTests` holds what each gives, and a Debug build carries them for the UI
  tests' stand-in of the picker of files (`-PrestoCVNextArchive`).
- **`*.expected.json`**: the fields each fixture states, which the table compares with what the import found.
- **`index.json`**: every fixture, its language, form and files.

## Changing it

- The people and their forms are generated: edit `Tools/ImportFixtures/people.py` or `generate.py`, then run
  `python3 Tools/ImportFixtures/generate.py` from the repository's root, and review the output like code.
- A trap is written by hand: add `traps/<name>.txt` and its `traps/<name>.expected.json`, then run the generator to
  list it in `index.json`.
- The scans are made from the PDFs by `python3 Tools/ImportFixtures/scans.py` (it needs Poppler's `pdftoppm` and
  Pillow); run it again when a PDF they are drawn from changes. It only lists the three scans on grey paper, which a
  study drew once and are kept as they are (`KEPT_SCANS`). Their layouts are recorded on a Mac:
  `RECORD_SCAN_LAYOUTS=<absolute path of this scans folder> swift test --package-path PrestoCVCore --filter
  VisionTextRecognizerTests/record`, which fails on purpose once it wrote them. Record them again when a system update
  changes what Vision reads, and review the change like code.
- The archives are made by `python3 Tools/ImportFixtures/archives.py`; change their text there, and the test with it.
- The layouts of `own-pdfs/` were recorded once on a Mac, in December 2026 (Line's in January 2027), and are kept as they are: they stand for the
  PDFs people already have. `OwnPDFRoundTripTests` in `PrestoCVApp` prints and imports with the designs of today; a new
  bundled design adds its case there.
- **Rows are never removed or weakened.** A defect found adds a fixture that fails, before its fix.
