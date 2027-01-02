# 0050. Print a CV in two columns when its design asks for a side column

- **Status:** Accepted (by the owner, 2027-01-02)
- **Date:** 2027-01-01
- **Related:** [ADR 0003](0003-one-pdf-renderer-per-platform.md), [ADR 0011](0011-typed-html-builder.md); [R8](../rules.md#r8-untrusted-input-enters-through-one-validating-boundary), [R10](../rules.md#r10-tests-are-fast-hermetic-and-at-the-right-level); issues #469 (this decision), #1045, #1053, #1054, #644, #467, #55

## Context

- **No design can put a section beside another.** The builder prints the header and the sections one under the other, and the design CSS refuses every property that places a box.
- **The owner wants two columns with the side one on the left,** read first, with the short sections (2026-12-07, #644; 2027-01-01, #469). The owner also decided that a design is a package the app applies to a CV to define its form alone, and that the design says which sections stand beside, and that the name, the title and the contacts stand in a header across the page, above both columns (2027-01-01).
- **Measured on 2027-01-01** with the two real renderers, on iPhone and iPad simulators (iOS 27.0) and a Mac (macOS 27.0.1), A4, invented CVs of 1 to 5 pages in three font schemes, 180 PDFs for each form and system:

  | Form | Text lost, cut or overlapping | Section title left alone | Order of the text in the PDF |
  |---|---|---|---|
  | Table cells | 0 | 0 | the markup's |
  | Floats with a stacking context | 0 | side column on the right: 2 on iPad, 2 on the Mac | the markup's |
  | Floats without it | not counted | not counted | the side column before the name |
  | Grid, as a control | 17 of 42 | not counted | not counted |

- **A word without a wrapping rule** widens the side column of a table.
- **A year beside a name that wraps** is read back in the middle of the name ("Safety / 2008 / course"), and the completeness check then refused a whole PDF: 99 of 5,198. With the year under the name there was none.
- **In a narrow column a long job's head was left alone at a page's foot** on the Mac and the iPad, whatever the size of the reserve that prevents it in the full width. It happened in 48 of 840 prints on the Mac and in 9 of 140 on the iPad. With the head and the first two descriptions in one unbreakable element: none in 5,400 prints on the Mac and 1,860 on the iPad. Why WebKit ignores the reserve there was not found.
- **Where the name and the contacts stand decides what is read first.** Six CVs, printed on the three systems:

  | Name, title, contacts | Read first | CVs with every section whole |
  |---|---|---|
  | Contacts in the side column, name in the main one | the contacts | 6 of 6 |
  | The same, main column first in the markup | the name; the contacts after the jobs | 4 of 6 |
  | Header across the page | the name, the title, the contacts | 6 of 6 |

- **A reader that rebuilds the lines by position mixes the columns** of page 1 when the narrow one is on the left. PDFKit's `page.string` does, in every PDF. Our import finds the columns by their lines, and on a page of few lines a contact line that crosses the gap between them hides it: of six CVs it read five in full with the header at the main column's edge, and two with the header at the page's.

## Decision

1. **The manifest may name a layout,** the closed key `layout`: `single`, which a manifest without the key has, or `sideColumn`. An unknown one is refused. The markup of `single` does not change by a byte.
2. **The markup of `sideColumn`** is `main.cv > header.cv-header`, then `div.cv-columns > (aside.cv-side, div.cv-main)`. The header is the one of a CV in one column: the name, the title and the contacts. The side column holds the sections the design names, the main one the others. The PDF's text has that order, the standard one of a CV. The side column comes before the main one because a page draws both its columns before the next page starts: after it, it would split a job that goes on to page 2. A design starts its header at the page's edge or at the main column's, with the padding and the margin it already has.
3. **The builder's base style owns the columns,** with `!important`: the cells of a table of fixed layout, the side one on the left with 33% of the width, and `overflow-wrap: anywhere` in both. Nothing stands beside them, so a column reaches the sides of the printed area and a design pads the columns, not the page. The design CSS gains no property: no `float`, `position`, `order`, table display or grid placement. A `display` other than `block` on the three containers is refused. Each column cuts what is painted past its sides: a box of 400 pt in the side column drew its border through the main one's text, and one that overflowed the main column to the left covered the side one's with its background, in PDFs that passed every check (printed on 2027-01-02 on iPhone, iPad and Mac). It cuts at its sides only: cut above too, an accent of a low first line lost 5.6 pt on the Mac. **What a column shows is its whole width:** the containers have no border at their sides and the table no padding there. With a border of 14.4 pt on the main column the last letter of its lines was hidden under it, and with one on the side column up to 12 pt of each line, in PDFs that passed every check (printed on 2027-01-02 on a Mac). The page opens with 7 pt of room above the header, for the letters that stand over a low line.
4. **The design names the sections beside,** in the closed manifest key `sideSections`: skills, languages, certifications, profiles, interests, each at most once. The key comes with `sideColumn` and only with it. The summary, the experience and the education are refused, since they hold running text and a third of the page is too narrow for it. The contacts are no section and never stand beside.
5. **The order is content, so each column keeps the CV's.** `SectionPlacement` applies the design's list and has none of its own. As a safety it puts a section beside only as long as the column ends on page 1, by an estimate of its lines and of the header's above it. What does not fit stays whole in the main column, in its place in the CV's order: a section too tall on its own, then the last ones backwards. With nothing beside, the CV prints in one column.
6. **A design never changes the words,** in the PDF or in the saved CV. Nothing about the layout is stored with the CV. A placement chosen by the person is a later decision, with #55.
7. **Dates stand under names in the side column:** an entry there has a stacked head, whatever form the design names.
8. **The PDF is checked for what two columns can break** besides missing text: the header and, under it, each column, read by where their lines lie, hold their own texts in the document's order, no line is cut at a page's edge or ends more than 1 pt past its column, and none lies over another. With nothing beside, the one column is the page, whose edges are checked for every CV.
9. **A long entry keeps its start together by its markup.** An entry of six descriptions or more, which may break across pages, holds its head and its first two descriptions in `div.cv-entry-start`, which never breaks. One column keeps its own rule and its bytes.
10. **The markup contract stays at version 2.** The layout is a form a design opts into, whose classes only that form emits.

## Consequences

- Two-column designs differ by colour, type, lines and spacing, never by where the columns are. Another arrangement needs code.
- **A line between the columns cannot be a border of a container.** A design that wants one (none of the first two does) needs a form of the builder's own, which keeps the edges known.
- **The width is form too.** It stays 33% because no other was measured, and may become a bounded value of the manifest once others are.
- Every later rule of the base style must hold in both containers.
- **A tall header leaves the side column less room:** a name on two lines can send a short section to the main column.
- **A CV with nothing to put beside** keeps the header where the design starts it, also at the main column's edge, above sections that take the page.
- **What still fails:** programs that rebuild lines by position mix the columns, so one column stays the safer choice for online applications. Our own import loses jobs or studies of a one-page CV whose header starts at the page's edge, until it stops counting the header's lines when it looks for the columns.
- **Colour to the paper's edge is a later step.** CSS stops at the page's margins; drawn natively under the text it reached all four edges on iPhone, iPad and Mac (measured on 2027-01-01, #1045). It needs its own decision.
- **Enforced by:** the golden HTML of both layouts and of every bundled design; `MarkupContractPageTests`; `SectionPlacementTests`; `ColumnCompletenessTests`; the checks of decisions 8 and 9 on the PDFs of both native renderers (`NativeRendererChecks.sideColumns`, and by the ink on the page `sideColumnsShowTheirLines` and `sideColumnsShowTheirFirstLine`).

## Alternatives considered

- **Floats.** As safe for the text, but they left a section's title alone, need a stacking context to keep the order, and end a column's line and background with its own text.
- **Grid.** The CSS made for this, and it cuts lines at a page's end.
- **Flex.** No fault in 42 PDFs for each system, but flex containers cut lines in other nestings (#467, #638).
- **Let a design place boxes** (`float`, `grid-column`). An untrusted stylesheet could then move or cover content.
- **The contacts in the side column,** with the name in the main one. Built first and replaced: the contacts are read before the name, and with the main column first in the markup they come after the jobs, where both CVs of two pages had a job split by the whole side column.
- **The side column on the right.** PDFKit then reads the columns apart. The owner chose the left.
- **Let the app choose the sections beside,** one list for every design. That is form, and form belongs to the design.
- **Store the placement with the CV now.** It changes the document's schema before anyone has used two columns.
