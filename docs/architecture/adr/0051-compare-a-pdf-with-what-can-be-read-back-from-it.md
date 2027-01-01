# 0051. Compare a PDF with what can be read back from it

- **Status:** Proposed
- **Date:** 2027-01-01
- **Related:** [ADR 0011](0011-typed-html-builder.md) (changed by this one in one sentence), R8, issue #1041
- **Evidence:** [the readings](evidence/0051-compare-a-pdf-with-what-can-be-read-back-from-it.md)

## Context

- **What ADR 0011 says.** "Every text node must occur in the PDF text at least as often as in the document, ignoring case and spacing."
- **What happens.** A CV with an emoji, "▸", or words in Chinese or Japanese cannot be exported: a text is reported missing though the page shows it.
- **Why.** A PDF keeps glyphs, and PDFKit works the characters out from them. Measured on iOS 26.5, iOS 27.0 and macOS 27 in the three font schemes:
  - an emoji is an image with no text, and the words after it may be read on a later line;
  - characters drawn with one glyph come back as one of them: 工 as the radical ⼯, ▸ as ‣;
  - invisible characters do not come back, and composed and compatibility forms may be exchanged.

## Decision

Only the measure in that sentence changes. Every word still needs its own place in the PDF text, as often as the document has it, on every export. A sign that is printed as a picture has no text, so it is counted (point 2).

1. **One form for both texts.** The document's text and the PDF's are brought to the same form before they are compared: case and spacing ignored as before, compatibility and composed forms made one, invisible characters left out, and one character for all those a system font draws with one glyph. That table holds only measured pairs.
2. **Signs are counted against pictures.** A sign the system may draw as a picture needs its character in the PDF text, or else a picture on the page. A sign that was read as text in every measurement ("©", "→") is text and needs its character.
3. **The words of a text keep their order.** Those after a sign may be read further down than those before it, never earlier.
4. **What stays refused:**
   - a document with words written from right to left is compared as ADR 0011 says, unchanged, so most Arabic, Persian and Hebrew CVs are refused;
   - signs drawn with no character (➔, ➜, ✱), characters no font draws, and scripts whose letters the reader moves or loses (Devanagari, Tamil, Sinhala, Khmer, Burmese).
5. **The work has a bound.** A search that passes it, or is cancelled, counts as incomplete.

## Consequences

- CVs with emoji and list signs, and in Chinese, Japanese and Korean, can be exported.
- **What the check can no longer see:**
  - one character printed in the place of another of the same form ("m²" and "m2", "▸" and "‣");
  - a lost sign, when the page has a picture that is not one of the CV's signs. Our pages have none: designs cannot load images, and the printed tests check that a CV without signs has no picture;
  - where a sign is: one printed beside another text passes, as long as the page has it;
  - which sign is lost: every text with one is named;
  - another text read between the words before a sign and those after it.
- A new system version may draw other characters alike. The printed tests, run on each system, show it as a refused CV, not as a lost text.
- Unit tests hold the measured readings; the printed tests hold whole CVs on the real renderers, each also printed without one of its texts.

## Alternatives considered

- **Leave the signs out of the comparison.** A lost emoji would pass unseen.
- **Accept a PDF when most of a text is found.** A lost word would pass.
- **Ask the person to remove the signs.** The page is right, and the fault is in the check.
- **Loosen the comparison for words from right to left as well** (any order, unread letters). Tried and taken out: it accepted documents with a text missing. It needs a decision of its own.
