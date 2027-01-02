# Document markup contract and design CSS grammar

This document defines two things, both normative ([ADR 0011](../../docs/architecture/adr/0011-typed-html-builder.md)):

- the HTML structure that `CVRendering` produces from a `CVDocument`;
- the CSS a design may use to style it.

A design declares the contract version it targets in its manifest (`markupContract`), and the validator rejects any other version. A design store still lists a design it saved for an older version, but refuses it when read; the sync replaces a bundled one with its new version.

The manifest also names the design's default palette (`defaultPalette`: `ink`, `slate`, `ocean`, `plum` or `bordeaux`) and default font scheme (`defaultFonts`: `system`, `serif`, `rounded` or `avenir`), both required and written as identifiers; a user's choice that names none, or one the catalog does not know, falls back to them. `avenir` prints no ligatures, so that each letter keeps a box of its own in the PDF. It may also name the forms of markup its CSS is written for, one optional key each, whose first value is the one a manifest that does not name the key has: an entry's head (`entryHead`: `stacked` or `twoLines`; see [Entry heads](#entry-heads)), the page's header (`header`: `stacked` or `contactsBeside`; see [Headers](#headers)), a section's title (`sectionTitle`: `plain` or `marked`; see [Section titles](#section-titles)), a description of several lines (`descriptions`: `paragraphs` or `bulleted`; see [Lists](#lists)), what stands between two skills or two interests (`inlineLists`: `spaced` or `commas`; see [Lists](#lists)), and where the sections go (`layout`: `single` or `sideColumn`; see [Side column](#side-column)). With `sideColumn` it also names the kinds of section that stand beside (`sideSections`: `skills`, `languages`, `certifications`, `profiles`, `interests`), and only then. An unknown form is rejected, and a first value is stored without its key. Its `version` is `MAJOR.MINOR.PATCH`, each part `0` or one to nine ASCII digits without a leading zero, and versions are compared by number. Its `name` is one line of 1–80 Unicode scalars and its `description` up to 500; neither holds a control character (a description may span lines with `\n`), a line or paragraph separator or a bidirectional override. The validator rejects an unknown identifier, a malformed version, and a name or description outside these bounds.

The source of truth is code in `CVDesignCatalog`: `MarkupContract` for the structure, `allowedProperties` for the properties. This page must match that code exactly. That code is `CSS.swift` and `MarkupContract.swift` in `CVPDFExporter/Sources/CVDesignCatalog/`, with the attack fixtures in `CVPDFExporter/Tests/`. `MarkupContractPageTests`, in `CVPDFExporter/Tests/CVDesignCatalogTests/`, reads this page through `Bundle.module`, since its test target copies it, and fails when it and the code disagree: the sets must be equal, and every documented value and bound is probed at its edges.

## Version 2

### Structure

```
html[lang]
└── body
    └── main.cv[data-schema]
        ├── header.cv-header                            "header": "stacked", or no key
        │   ├── h1.cv-name
        │   ├── p.cv-title            (if present)
        │   ├── p.cv-contact          (email, if present)
        │   ├── p.cv-phone            (if present)
        │   ├── p.cv-location         (if present)
        │   └── a.cv-website[href]    (if present and a valid WebLink; its text is the href)
        ├── header.cv-header                            "header": "contactsBeside"
        │   ├── div.cv-identity
        │   │   ├── h1.cv-name
        │   │   │   ├── span.cv-name-first    the first word (if there are two or more)
        │   │   │   └── span.cv-name-rest     the other words, or the only one
        │   │   └── p.cv-title            (if present)
        │   └── div.cv-contacts           (if there is a contact) the contacts as above, each of them holding
        │       ├── span.cv-contact-icon      the builder's drawing of its kind
        │       └── span.cv-contact-text      its text
        ├── div.cv-columns                "layout": "sideColumn" only, and only with a section: it holds every section
        │   ├── aside.cv-side             (if it has a section) the sections beside, each as below, in document order
        │   └── div.cv-main               the other sections, each as below, in document order
        └── section.cv-section[data-section=<kind>]      one per non-empty section, in document order
            ├── div.cv-section-start                    the title and the first entry, kept on one page where it fits
            │   ├── h2.cv-section-title                 localised heading, in span.cv-section-title-text when "sectionTitle" is "marked"
            │   └── the first entry                     (skills, profiles, interests: none, the entries all follow)
            └── the other entries, each one of:
                experience, education,
                certifications:          article.cv-entry               "entryHead": "stacked", or no key
                                         ├── h3.cv-entry-title        role / degree / certification name
                                         ├── p.cv-entry-subtitle      company / school / issuer
                                         ├── p.cv-entry-location      (experience: if present)
                                         ├── p.cv-entry-period        (if present; certifications: the year)
                                         ├── p.cv-entry-description   (if present)
                                         └── a.cv-entry-link[href]    (certifications: if present and valid; its text is the href)
                                         p.cv-entry-description          "descriptions": "bulleted", a line that gets a bullet:
                                         │                               also of class .cv-entry-item
                                         └── span.cv-entry-bullet     the bullet, before the line's text
                                         article.cv-entry               "entryHead": "twoLines"
                                         ├── div.cv-entry-head                 (if a line has a part)
                                         │   ├── div.cv-entry-title-line       (if the title or the period is present)
                                         │   │   ├── h3.cv-entry-title
                                         │   │   └── p.cv-entry-period
                                         │   └── p.cv-entry-subtitle-line      (if the subtitle or the location is present)
                                         │       ├── span.cv-entry-subtitle
                                         │       └── span.cv-entry-location    after a middle dot when the subtitle is present
                                         ├── p.cv-entry-description   (if present)
                                         └── a.cv-entry-link[href]    (certifications: if present and valid)
                                         article.cv-entry               "layout": "sideColumn", six descriptions or more
                                         ├── div.cv-entry-start                the head and the first two descriptions, each in its form
                                         └── the other descriptions, then the link, as above
                summary:                 p.cv-summary
                skills:                  span.cv-skill[data-rating=1…5]   (data-rating only when rated)
                                         └── span.cv-skill-level      (only when rated) its text is n/5, after the name and a no-break space
                languages:               p.cv-language > span.cv-language-level
                profiles:                a.cv-profile[href]
                                         ├── span.cv-profile-platform
                                         └── span.cv-profile-url      its text is the href
                interests:               span.cv-interest
```

**Inline text never runs together.** Adjacent inline entries (skills, profiles, interests) are separated by one space in the markup, or by a comma and a space between skills and between interests where the manifest says so (`inlineLists`, see [Lists](#lists)). So are a profile's platform and URL. The space is not a field for completeness.
- In normal flow, and between `inline-block` boxes, the space is rendered. Skills and interests are always in normal flow, since a section stays a block (see [Pages](#pages)).
- Flex and grid layouts drop it, for example on a profile or on the first line of a two-line head. So a rule that sets `display: flex`, `inline-flex` or `grid` must also set `gap` or `column-gap`, with a column gap of at least 3pt (0.25em); otherwise the stylesheet is rejected (review round 5).
- The native renderer tests check the separation in the printed text: `flex and grid keep inline entries apart`, on macOS and on the iOS simulator (#78).

**A skill's level prints as text.** A rated skill holds its level after its name, in `span.cv-skill-level`, as "n/5" (for example "Swift 4/5"); an unrated skill holds its name only. A no-break space separates the name from the level, so the two stay on one line; designs cannot set `white-space`. The level is a text node, so completeness counts it and a design cannot hide it. `data-rating` stays on the skill for designs that style it by rating. The bundled designs print it in every design (`every bundled design prints a rated skill's level as n/5 after its name`, on Linux with the fake renderer and on macOS and the iOS simulator with the native ones, #619).

**Links print their destination.** Every link's destination is printed as text, exactly as its `href`.
- Whether a PDF keeps clickable link annotations depends on the platform's PDF path. The printed text is what completeness checks ([R8](../../docs/architecture/rules.md#r8-untrusted-input-enters-through-one-validating-boundary)), so a PDF that keeps a link's label but loses its destination fails.
- The macOS renderer keeps one link annotation per link, and its tests check that the destinations match the `href`s. The iOS renderer keeps none, and its test fails if that changes (`the annotations match the builder's hrefs, or the platform keeps none, as recorded`, #78).
- The builder's own base style sets `a { overflow-wrap: anywhere }`, so a long destination wraps instead of running off the page. Designs cannot set `overflow-wrap`.

### Headers

The header has the form the manifest names (`HeaderForm`, #1052). Either way the markup is in reading order: the name, the title, the email, the phone, the place, the website.
- **`stacked`**, the form of every design that names none: each a block of its own.
- **`contactsBeside`**: the name and the title in `div.cv-identity`, the contacts in `div.cv-contacts`, so a design can set the two side by side, for example with the header as a flex row. The name is in two parts with a space between them, its first word and the others, so a design can give each its weight; that is a rule of type, and says nothing of which word is the family name. Each contact starts with a drawing of its kind (an envelope, a telephone, a pin, a globe): one of the builder's own fixed shapes, 11pt wide and high, in the `color` of its `span.cv-contact-icon`, with no text and hidden from assistive readers. A design cannot bring a drawing. An email may break after its "@", and a word too long for its group wraps.

### Section titles

A section's title has the form the manifest names (`SectionTitleForm`, #1052).
- **`plain`**, the form of every design that names none: the heading, in `h2.cv-section-title`.
- **`marked`**: the heading's words are in `span.cv-section-title-text` inside it, a box as wide as the words. So a design can draw two lines: a thin one under the whole title, its `border-bottom`, and a thick one under the words, the `border-bottom` of the span. The builder's base style lets the thick one rest on the thin one. What the span sets under its words is above the title's last line, so the limits of a title's bottom spacing (see [Pages](#pages)) do not count it.

### Lists

A description of several lines prints one paragraph for each, in the form the manifest names (`DescriptionForm`, #1052).
- **`paragraphs`**, the form of every design that names none: the lines alone.
- **`bulleted`**: when the description has two lines or more, each is also a `.cv-entry-item` and starts with a bullet ("•") in `span.cv-entry-bullet`, 10pt before its words, and a line that wraps goes on under its words. A line the person started with a mark prints as they typed it, as in every other design, and gets no second one. A mark is a sign before a space ("-", "–", "—", "*", "·", "»", or a symbol such as "✓", "➢" and "→", but not "+" or ">" before an amount); "-", "–", "*" or a symbol on a letter ("-Filing", so not "-5%"); "•", "◦", "▪", "‣" or "●" before anything; or a number that counts the lines from the first ("1.", "1)", "(1)" or "a)", two or more in sequence, with other lines between them or not). Another number is a word, as in "24. Dezember". A description of one line has none. The bullet is not a field for completeness.

What stands between two skills, and between two interests, has the form the manifest names (`InlineListForm`, #1052).
- **`spaced`**, the form of every design that names none: a space, so the design sets the entries apart.
- **`commas`**: a comma and a space, after a skill's level when it has one ("Excel 4/5, Archiving"). The entries then read apart wherever the text goes. Profiles keep the space.

### Entry heads

The head of an experience, education or certification entry has the form the manifest names (`EntryHead`, #644). Either way the markup is in reading order, which is the order of the PDF's text whatever the design does: a design cannot reorder content.
- **`stacked`**, the form of every design that names none: the title, the organisation, the place and the dates, each a block of its own, in that order.
- **`twoLines`**: the title and the dates in `div.cv-entry-title-line`, then the organisation and the place in `p.cv-entry-subtitle-line`, both in `div.cv-entry-head`, so the text reads the title, the dates, the organisation, the place. The builder joins the organisation and the place with a middle dot between spaces (" · "), which is not a field for completeness; a part with no value is left out with its dot, and a line with no part is left out. The builder's base style keeps `div.cv-entry-head` whole, so the title and the dates never sit on another page than the organisation and the place. A design lays the first line out, for example as a flex row with the dates at its end (`justify-content: space-between`, with the column gap any flex container sets).
- The native renderer tests print each bundled design's fixture and check the order of the head's text in the PDF on macOS and on the iOS simulator; the Linux tests check the markup and the text nodes.

The three classes of the two-line head appear only in a design that chooses that form. They are additive: a design written for the stacked head selects nothing new, so the contract's version stays 2 (see the rule under [Changelog](#changelog)).

### Side column

With `"layout": "sideColumn"` the CV stands in two columns (#469, [ADR 0050](../../docs/architecture/adr/0050-print-a-cv-in-two-columns-when-its-design-asks-for-a-side-column.md)): the header, with the name, the title and the contacts, stands across the page as in one column, in either form (see [Headers](#headers)), and under it the sections the design names are in `aside.cv-side` and the others in `div.cv-main`. The markup is in that order, which is the order of the PDF's text.
- **The side column is on the left** and takes 33% of the page, the main one the rest. The builder's base style lays them out as the cells of a table, with `!important`, and wraps a word too long for its column. Nothing stands beside the columns: the side margins and paddings of the page are zero, and a design pads the columns instead. It sets the padding and the background of `aside.cv-side` and `div.cv-main`, and no width. Borders at the left and the right of `.cv`, of `div.cv-columns` and of the columns are not drawn, nor is a padding at the sides of `div.cv-columns`: they would narrow or move what a column shows, and hide the end of a line. A `display` other than `block` on them is rejected.
- **Nothing is painted past a column's sides:** the base style cuts a box wider than its column there, with its border and its background, so a design cannot cover the other column. A line that ends more than 1pt past its column is reported, and the design or the PDF is refused. Above and below, a column cuts nothing, so an accent over a low first line is printed.
- **The page opens with 7pt of room** above the header, which a design cannot take away: the letters of a large name in a low line stand over that line, and the check would take it for a line cut at the page's edge. In large type a low line that opens a later page has no such room: give a section's title a top padding or a higher line.
- **The header starts where its padding and margin say:** at the page's edge, or at the main column's text. One length stops at 48pt, but an `em` is the header's own, whose text sets its own sizes: `font-size: 28pt; margin-left: 4em; padding-left: 4em` starts it 224pt from the edge, where the main column of an A4 page (196pt) has its text under 28pt of padding.
- **A header that the check cannot read is refused:** keep the name alone in its row, or set the contacts beside it in the form for that (`"header": "contactsBeside"`), on its right. In the stacked form a contact that wraps beside the name comes back from the PDF joined with it in one tall line, the contacts of a grid header may come back mixed, and a header taller than the first page is not found. The export then says that text is missing.
- **The manifest names the sections beside** in `sideSections`, which this layout needs and no other takes: kinds from the list above, each at most once, in any order. The summary, the experience and the education are refused: a third of the page is too narrow for running text.
- **Each column keeps the document's order** of its sections. The builder (`SectionPlacement`) puts a named section beside only as long as the column ends on the first page, by an estimate of its lines and of the header's above it. What does not fit stays whole in the main column, in its place among the others: a section too tall on its own, then the last ones backwards. With no section beside, `aside.cv-side` is left out and the main column takes the page.
- **The design changes the form alone:** the same CV in another layout has the same texts, in another order.
- **An entry in the side column has a stacked head**, whatever `entryHead` names: a year beside a name that wraps is read back in the middle of the name.
- **A long entry holds its head and first two descriptions in `div.cv-entry-start`,** which the base style keeps whole: in narrow text the reserve described under [Pages](#pages) left heads alone at a page's foot. A rule for descriptions uses `.cv-entry-description` and not `.cv-entry > .cv-entry-description`.
- Both columns go on from page to page, each at its own pace.

The four classes and the element `aside` appear only in a design that chooses this layout. They are additive, as the classes of the two-line head are.

### Pages

The renderers print on the page size, A4 unless the caller says otherwise. Every page keeps 36pt free at its top and at its bottom, the pages after the first too; a design's top padding on `.cv` only applies where the document starts. The left and right margins are the design's: its padding on `.cv`. An entry that is not the first of its section is kept whole when it has five lines or fewer, whatever the design says, and moves whole to the next page when it does not fit: a design need not set `break-inside: avoid` on it (#638). A longer one breaks between two lines, with its head and at least two lines on the first page and at least two lines on the next, and a design cannot change that either. A section's first entry, which breaks under its title, also keeps at least two lines on the next page.

The builder's own base style decides these things whatever the design says, with `!important`, which a design cannot use (#467):
- **A title is never alone at the foot of a page.** Neither print path honours `break-after: avoid`, so a design cannot keep a title with what follows it by itself. The title, kept whole, holds an empty block under its last line, as tall as what must follow it, that never breaks across pages and gives back all but 1px of its room: where the page's foot cannot hold it, the title moves to the next page with its section. The block covers the title's bottom padding and bottom margin at the limits below (each the larger of 1em and 12pt), its bottom border at the border limit (the larger of 0.3em and 4pt), and the next line, a first row of skills included (the larger of 2.5em and 30pt; 23pt at most in the bundled designs). When the first entry has a description, the room for what follows is at least 150pt, on top of the title's bottom padding, margin and border (the entry's head, title, organisation, place and dates, and its first line: 143pt at most). A forced break between a title and what follows it is ignored; a break before a section, or after a first entry, stays. A section's title and its first entry are one block, `div.cv-section-start`, which does not break across pages where it fits on one, so a short first entry moves with its title; a longer one breaks inside, under its title. An inline section's start holds its title alone, since its entries can fill more than a page.
- **The room is enough because a design is bounded there.** A stylesheet is rejected, with the reason, if a rule that could style a section's title (`h2.cv-section-title`) sets a bottom padding or a bottom margin above 1em or 12pt, or a `display` other than `block`; if a rule that could style a section's start (`div.cv-section-start`) sets a `display` other than `block`, or any bottom padding, bottom border or bottom margin; or if a rule that could style the document (`main.cv`), a section (`section.cv-section`) or a side column's containers sets a `display` other than `block`. A flex or grid container printed across pages cuts lines at a page's end, loses text and leaves a section's start at a page's foot, in WebKit on both print paths, so no reserve can hold there. For the same reason an entry prints as a block whatever `display` a design gives it: the base style sets it, since an entry may break across pages (#638). An entry's lines, profiles and the header may still use flex and grid. The limits are `MarkupContract.titleBottomSpacing` and `MarkupContract.borderWidth` (#467).
- **Nothing follows the last line,** so a full last page never pushes out a blank one: the bottom margins of `body`, of `.cv` and of the last element at every depth below `.cv` (`.cv > :last-child`, `.cv > :last-child > :last-child`, and so on, in a side column too), and the bottom padding of `.cv` and of the columns, are zero. The page's own 36pt is the space at its foot. A bottom padding or border a design puts on another last element still prints.
- **The document's lines are as high as the letters need:** a line lower than its font's letters reaches, at the top of a page, into the page before, and the iPhone's and iPad's PDF then holds its text twice (#1052). A font scheme declares the smallest line height it needs (`FontScheme.smallestLineHeight`; `avenir` does, the others need none), and where the line height a design gives `main.cv` is lower, the builder prints the scheme's. A rule that gives an element a line height of its own keeps it. In the page's header that is safe, since nothing stands before the first page. A section's title and an entry's title are kept whole, so only their first line can open a page, and a `padding-top` of a point or two gives it the room; a line of a summary or of a description may open a page anywhere in its text, so it needs the height itself. **A limit:** nothing refuses a design that sets such a line low with no room above it, in any font scheme: with a line height of 1 a title or a description line at a page's end prints on both pages, cut, and the export's check passes the PDF, since it looks for missing text and not for text printed twice.
- **The text keeps the design's sizes:** an iPhone's text autosizing, which enlarges the text of a page wider than the screen, is off (`-webkit-text-size-adjust: none`). With it on, the iOS print path left titles alone at a page's foot.

### Selectable by a design

| Kind | Values |
|---|---|
| Elements | `main`, `header`, `aside`, `section`, `div`, `article`, `h1`, `h2`, `h3`, `p`, `span`, `a` |
| Classes | `cv`, `cv-header`, `cv-name`, `cv-title`, `cv-contact`, `cv-phone`, `cv-location`, `cv-website`, `cv-identity`, `cv-name-first`, `cv-name-rest`, `cv-contacts`, `cv-contact-icon`, `cv-contact-text`, `cv-section`, `cv-section-start`, `cv-section-title`, `cv-section-title-text`, `cv-summary`, `cv-entry`, `cv-entry-title`, `cv-entry-subtitle`, `cv-entry-location`, `cv-entry-period`, `cv-entry-description`, `cv-entry-item`, `cv-entry-bullet`, `cv-entry-link`, `cv-entry-head`, `cv-entry-title-line`, `cv-entry-subtitle-line`, `cv-columns`, `cv-side`, `cv-main`, `cv-entry-start`, `cv-skill`, `cv-skill-level`, `cv-language`, `cv-language-level`, `cv-profile`, `cv-profile-platform`, `cv-profile-url`, `cv-interest` |
| `[data-section=…]` | `summary`, `experience`, `education`, `skills`, `languages`, `certifications`, `profiles`, `interests` |
| `[data-rating=…]` | `1` … `5` |
| Pseudo-classes | `:first-child`, `:last-child`, `:only-child` |
| Combinators | descendant, `>`, `+`, `~`; selector lists with `,` |
| Custom properties (read only, through `var()`) | `--color-text`, `--color-primary`, `--color-background`, `--color-tint`, `--color-line`, `--font-body`, `--font-heading` |

### Design CSS grammar

**Lexical rules.** The stylesheet must be printable ASCII outside comments. The following are rejected anywhere, including inside comments and strings:
- `<`;
- `\` (CSS escapes);
- control characters;
- numbers with more than nine digits before the decimal point.

Comments are dropped. Strings may appear only as `[data-section="…"]` values. The emitted stylesheet is the canonical re-serialisation of the validated tokens: no comments, no redundant whitespace, lower-case properties and keywords.

**Structure.** A stylesheet is a sequence of rules `selector-list { declarations }` and of `@media print|screen|all { rules }`. Rules cannot be nested. No other at-rule is allowed.

**Rejected outright:**
- ids, the universal selector `*` (it also reaches the document root), attribute selectors other than the two above, pseudo-elements, functional pseudo-classes (`:has()`, `:not()`, `:nth-*()`), and any element or class outside the contract;
- custom property declarations (`--x: …`), `!important`, and every function except `var()` on the variables above.

**Declarations.** Only these properties exist. Any other property, or a value outside the bounds, rejects the whole stylesheet.

Units and bounds:
- Lengths are written in `pt`, `px`, `em` or `rem`, and `%` where the table allows it.
- `px` is checked after conversion (1px = 0.75pt).
- A bare `0` is allowed only where 0 is within the bounds, so `font-size: 0` is rejected.

| Property | Allowed values |
|---|---|
| `color` | `var(--color-text)` or `var(--color-primary)` |
| `border-color` | `var(--color-text)`, `var(--color-primary)` or `var(--color-line)` |
| `background-color` | `var(--color-background)`, `var(--color-tint)` or `transparent` |
| `print-color-adjust` | `economy`, `exact` |
| `font-family` | `var(--font-body)` or `var(--font-heading)` |
| `font-size` | 7–48 pt (px converted). Relative units are refused: `em` and `%` compound through nesting, and `rem` follows the root's size, so only an absolute size keeps the floor. |
| `font-weight` | a number 100–900, `normal`, `bold` |
| `font-style` | `normal`, `italic` |
| `font-kerning` | `auto`, `none` |
| `line-height` | a number 1–3, `normal`. Under a font scheme with a smallest line height the document's own is raised to it (see [Pages](#pages)) |
| `letter-spacing` | 0–3 pt; 0–0.3 em/rem |
| `text-transform` | `none`, `uppercase`, `lowercase`, `capitalize` |
| `text-align` | `left`, `right`, `center`, `justify`, `start`, `end` |
| `text-decoration` | `none`, `underline` |
| `margin`, `padding` | 1–4 lengths, each 0–48 pt; 0–4 em/rem |
| `margin-top`, `-bottom`, `-left`, `-right`; `padding-top`, `-bottom`, `-left`, `-right` | one length, 0–48 pt; 0–4 em/rem |
| `border`, `border-top`, `-bottom`, `-left`, `-right` | in any order: a width of 0–4 pt (0–0.3 em/rem), a style (`solid`, `dashed`, `dotted`, `none`), a colour as for `border-color` |
| `border-radius` | 0–16 pt; 0–1 em/rem |
| `display` | `block`, `inline`, `inline-block`, `flex`, `inline-flex`, `grid`; a rule that sets `flex`, `inline-flex` or `grid` must also set `gap` or `column-gap` |
| `flex-direction` | `row`, `column` |
| `flex-wrap` | `wrap`, `nowrap` |
| `flex` | a number 0–10 |
| `justify-content` | `flex-start`, `flex-end`, `center`, `space-between`, `space-around`, `start`, `end` |
| `align-items` | `flex-start`, `flex-end`, `center`, `baseline`, `stretch`, `start`, `end` |
| `gap` | 1 length (row and column) or 2 lengths (row, then column): row 0–48 pt, 0–4 em/rem; column 3–48 pt, 0.25–4 em/rem |
| `row-gap` | one length, 0–48 pt; 0–4 em/rem |
| `column-gap` | one length, 3–48 pt; 0.25–4 em/rem |
| `grid-template-columns` | 1–4 tracks, each 0.1–10 `fr`, 36–600 pt, 3–40 em/rem, or 10–100 % |
| `width`, `max-width` | 36–600 pt; 3–40 em/rem; 10–100 % |
| `break-inside`, `page-break-inside` | `auto`, `avoid` |
| `break-before`, `break-after` | `auto`, `page`, `avoid` |

Anything that could load a resource, or hide, move, reorder or inject content, is absent from this table by design. That includes `position`, `transform`, `zoom`, `filter`, `mask`, `clip`, `overflow`, `visibility`, `opacity`, `height`, `content`, `list-style`, `quotes`, counters, `direction`, `unicode-bidi`, `order` and grid placement. The palette itself only exists with readable contrast ([R8](../../docs/architecture/rules.md#r8-untrusted-input-enters-through-one-validating-boundary)).

**Tones.** Each palette has two pale tones beside its three colours (#1052): `--color-tint`, a ground under text, on which the palette's text and primary colours keep 4.5:1, and `--color-line`, for a thin line, which carries no meaning and no text. The builder defines them only for a design that reads one. The print paths leave a `background-color` out unless the rule also sets `print-color-adjust: exact`, so a box with a ground needs both, and the meaning may not rest on the ground.

## Changelog

| Version | Change | Compatible with |
|---|---|---|
| 1 | Initial contract (2026-09-28): structure, contact fields, certifications, links that print their destination, spaces between inline entries, an experience's location, CSS grammar with absolute font sizes and no universal selector. | — |
| 2 | A section's title and its first entry are wrapped in `div.cv-section-start`, which does not break across pages where it fits on one (the title alone for skills, profiles and interests, whose entries follow it); the title keeps room for what follows it at a page's foot, so a title's bottom padding and margin are at most 1em or 12pt, and the title, a section's start, the sections and the document stay `display: block`; the base style ends the document at its last line (2026-11-21, #467). | not 1: the nesting changed, so `.cv-section > .cv-entry`, `.cv-entry + .cv-entry`, `:first-child` and `:last-child` no longer select what they did in block sections |
| 2 | Additive (2026-12-07, #644): the manifest may name an entry head form (`entryHead`), and the two-line form adds `div.cv-entry-head`, `div.cv-entry-title-line` and `p.cv-entry-subtitle-line`, with the organisation and the place as spans. A design that names no form gets the markup it had. | 2 |
| 2 | Additive (2027-01-01, #989): a design may set `font-kerning`. In large type a kerned pair such as "To" can come back from the PDF's text layer with a space inside the word. | 2 |
| 2 | Additive (2027-01-01, #1052): the manifest may name a form for the header (`header`), whose second form sets the contacts in a group of their own beside the name, with the name in two parts and a drawing before each contact. | 2 |
| 2 | Additive (2027-01-01, #1052): the manifest may name a form for a section's title (`sectionTitle`), whose second form holds the heading's words in `span.cv-section-title-text`. | 2 |
| 2 | Additive (2027-01-01, #1052): the manifest may name a form for a description of several lines (`descriptions`), whose second form starts each line with a bullet. | 2 |
| 2 | Additive (2027-01-01, #1052): the manifest may name what stands between two skills or two interests (`inlineLists`): a space, or a comma and a space. | 2 |
| 2 | Additive (2027-01-01, #1052): a palette has two pale tones, `--color-tint` for a `background-color` and `--color-line` for a border, and a design may set `print-color-adjust`. | 2 |
| 2 | Additive (2027-01-01, #469): the manifest may name a layout (`layout`), and the one with a side column puts the sections the manifest names (`sideSections`) in `aside.cv-side` and the others in `div.cv-main`, both in `div.cv-columns` under the header. A design that names none gets the markup it had. | 2 |

A change that could break an existing design bumps the version, for example removing a class, changing the nesting, or tightening a bound. Adding a class, a property or a wider bound does not, and neither does a form a design opts into in its manifest, whose classes only that form emits: they are additive, and the version stays.
