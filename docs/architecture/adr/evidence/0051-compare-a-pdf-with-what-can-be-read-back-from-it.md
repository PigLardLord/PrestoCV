# Evidence for ADR 0051: what PDFKit reads back

Measured on 2027-01-01 with the app's own renderers and the Compact design, in the three font schemes, on simulators with iOS 27.0 (iPhone and iPad) and iOS 26.5 (iPhone), and on macOS 27. iPhone and iPad gave the same readings.

## Single texts

417 prints on each iOS version, 342 of them without words from right to left:

| Comparison | iOS 27.0 | iOS 26.5 |
|---|---|---|
| Found as ADR 0011 compares | 133 | 133 |
| Found in the form of ADR 0051, pictures not counted | 204 | 204 |
| Found before and not now | 0 | 0 |
| Prints with words from right to left whose result changed | 0 of 75 | 0 of 75 |

The readings were saved before the reader reported pictures, so the prints with an emoji are not among the 204. They are in the unit tests, with their pictures.

| Printed | Read back |
|---|---|
| 🚀 uno | "uno" and one image; a flag, a family or a keycap is one image too |
| ▪ uno | "uno" and one image (system, rounded); "▪ uno" (serif) |
| ▶ uno | "▶ uno" (system, rounded); "uno" and one image (serif) |
| ▸ uno | "‣ uno" (system, rounded) |
| U+5DE5, in a Chinese word | U+2F2F, the radical with the same glyph |
| U+65E5, in a Japanese word | U+2F47, the radical with the same glyph |
| U+9EC4 | U+2EE9, a radical with no compatibility mapping |
| 〜 | ～ (macOS, serif) |
| ➔ uno | "uno", with no image: the arrow is drawn with no character |
| a private-use bullet | U+0000; the page shows a box |

Emoji characters read as text in every scheme and version: © ® ™ ↔ ♀ ♂ ♠ ♣ ♥ ♦ ⚕ ➡.

## Whole CVs

"▸ Controllo i giunti ✅ ogni giorno", in a CV's profile, was read as "‣ Controllo i giunti" and, some lines further down, "ogni giorno", in the four bundled designs.

## Time

Release build on a Linux PC, whole check, the comparison of ADR 0011 beside that of ADR 0051:

| Document | ADR 0011 | ADR 0051 |
|---|---|---|
| 1,000 words on 100 lines | 4.2 ms | 3.8 ms |
| The same, one line lost | 4.1 ms | 3.8 ms |
| 20,000 characters, a sign after each letter | 13 ms, refused | 25 ms |
| The same, one line lost | 12 ms | 328 ms, refused |
| 500 lines with two signs each, cut at the signs | 14 ms, refused | 25 ms |
| The same, one line lost | 14 ms | 16 ms |
