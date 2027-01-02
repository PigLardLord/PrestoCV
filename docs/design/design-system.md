# The design system

This document is the catalogue of the app's look. It lists every role, every token and every shared component of
`PrestoCVNext/DesignSystem`, each with a file of the app that uses it. A test (`LedgerTests`) holds these parts of
its tables to the code: every name of the folder has one row, in order; the first user of a row uses its name; a
colour row gives the values of its colour set, a token row the value in the code, and a symbol row the system symbol
of its case; the lines of the chapter on components name pieces of the folder, and every file of the folder that
holds a control has a line in the table that names a view the file declares. A part that is wrong fails
`Tools/check-linux.sh`. Review holds the other cells, such as what a piece is for. There is no gallery screen: this
document is the catalogue. The decision behind it is
[ADR 0044](../architecture/adr/0044-keep-the-look-in-one-folder-of-named-roles-and-shared-components.md).

How the tables of roles, of tokens, of motion and surfaces, of components and of the ledger are written, because a
test reads them:

- One name in each row, in backticks, in the first cell. No other text in backticks stands in a first cell.
- The rows of a table are sorted by name: the names of the first cells, compared in lower case, character by
  character, are in order. A pull request adds a line and seldom edits one.
- A name is written in full: `Spacing.small`, `ButtonEmphasis.preferred`. A type has a row of its own, and so has
  each of its cases and tokens. The tables of type roles, of colour roles and of symbols name the role alone,
  because each of those tables is about one type.
- A function is written with its argument labels: `motion(_:value:)`. A function with several forms has one row.
- The last cell of a row is the first user: the path of one file of the app that uses the name. The test checks that
  the file uses it.
- A dash (`—`) fills a cell that has no value.
- The table of pairs of "Contrast" is read as well (`ContrastPairsTests`), in a form of its own: eight cells in each
  row, the name of the pair alone in backticks in the first cell, and the rows sorted by name as above.

## The idea

A screen says what a thing is. The folder `PrestoCVNext/DesignSystem` says how it looks. A screen may write the
system's own styles, roles and components. It may not write a font, a hue, a symbol name, a look number, an animation,
a surface or a control style, and it does not read the text size or switch a layout by it.
`Tools/check-linux.sh` fails a pull request that does.

In a page you write no system control: a row, a button, a switch, a menu and a field come from the folder. You write
`Button` only in a bar, a menu, a swipe action or a dialog. A screen builds no row, no button and no other piece that
takes a tap: it takes them from the folder.

In this document a **screen** is a Swift file of the app outside the folder: today a file under
`PrestoCVNext/Features`, `PrestoCVNext/App` or `PrestoCVNext/Platform`.
**The folder** is `PrestoCVNext/DesignSystem`. A **look value** is a font, a colour, a symbol name, a number that sets
a size, a gap or a strength, an animation or a surface.

The app has one look, and no theme object. The look changes when a role file or a colour set is edited: see
"How to change the look".

## The four layers

From the bottom:

1. **The system's styles.** What SwiftUI gives and the system draws: `.primary`, `.secondary`, `.tint`, `.background`,
   a grouped form, the bars, the menus and the alerts. A screen may write them.
2. **Roles.** A role is a name for what a value marks: `.font(.lead)` is the first line of a block,
   `.foregroundStyle(.statusProblem)` is the mark of something that went wrong, `Spacing.medium` is the gap between
   blocks, `Image(symbol: .delete)` is what removes, `.motion(.quick, value:)` is a small change in place. Each kind
   of value has one home file in the folder.
3. **Components.** A component owns one repeated pattern and its accessibility: `ActionButton`, `InlineNotice`,
   `LabeledField`, `PageRow`, `StatusLine`, `ActionRow`. A component takes roles and words, never a colour, a font or
   a number.
4. **Screens.** A screen puts the system's views and the components together, and gives them words, a symbol role and
   an action. The words and the accessibility identifier stay with the screen.

| Kind of value | Home |
|---|---|
| fonts | `PrestoCVNext/DesignSystem/Typography.swift` |
| colours | `PrestoCVNext/DesignSystem/Colours.swift`, `PrestoCVNext/DesignSystem/FilledControl.swift` |
| names of symbols | `PrestoCVNext/DesignSystem/Symbols.swift` |
| numbers | `PrestoCVNext/DesignSystem/Tokens.swift` |
| animations | `PrestoCVNext/DesignSystem/Motion.swift` |
| glass and shadows | `PrestoCVNext/DesignSystem/Surfaces.swift` |

A fact of a platform is not a role. `PrestoCVNext/Platform/TextEditorInsets.swift` holds where the system's text
editor puts its first letter; a screen reads it from there. The folder holds no platform code (R11).

## How to use it

A screen is written with the system's views, the roles and the components. The names of the keys below are examples.

```swift
struct ExampleSettings: View {
    @Binding var remindsMe: Bool
    let version: String
    let share: () -> Void
    let clear: () -> Void

    var body: some View {
        Form {
            Section("example.section") {
                SwitchRow(isOn: $remindsMe) { Text("example.remind") }
                ActionRow("example.share", symbol: .share, action: share)
                ActionRow("example.clear", role: .destructive, action: clear)
            }
        }
        .formStyle(.grouped)
    }
}
```

The screen wrote the system's views (`Form`, `Section`, `Text`), a style that says what the screen is
(`.formStyle(.grouped)`), components, a symbol role, and keys of the string catalog. It wrote no frame, no smallest
height, no tap shape, no symbol name and no colour: the rows own them.

| Instead of … | a screen writes … |
|---|---|
| `.font(.headline)` | `.font(.lead)` |
| `.foregroundStyle(.red)` on the mark of a problem | `.foregroundStyle(.statusProblem)` |
| `.padding(16)` | `.padding(Spacing.medium)` |
| `.animation(.easeInOut(duration: 0.2), value: x)` | `.motion(.quick, value: x)` |
| `.shadow(…)` under a page | `.pageShadow()` |
| `.buttonStyle(.glassProminent)` on the main button of a bar | `.prominentBarButton()` |
| `Image(systemName: "trash")` | `Image(symbol: .delete)` |
| `Label("key", systemImage: "plus")` | `Label("key", symbol: .add)` |
| a large symbol sized with `.font(.system(size:))` | `Glyph` |
| a `Label` with a coloured mark and small words | `StatusLine` with a `Tone` |
| `.padding(Spacing.large)` and `.readableWidth()` on the column of a screen | `.screenColumn(.standalone)` |
| a `Button` whose label is a stack with a frame and a tap shape | `ActionRow` |
| a `Picker` with `.pickerStyle(.menu)` and a smallest height | `ValueMenu` |
| a `NavigationLink` with words, in a page | `PageLinkRow` |
| a `Toggle` in a page | `SwitchRow` |
| `if textSize.isAccessibilitySize { … }` | `SideBySide`, `NameAndValue` or `sheetDetents()` |
| a toolbar with a title and one button that closes a sheet | `.sheetTitleBar(…)` |

To find the right name, read the tables below: each row says what the role or the component is for. If nothing fits,
see "How to add a role or a component".

## Type roles

Home: `PrestoCVNext/DesignSystem/Typography.swift`. A row names a static of `Font`, which a screen writes as
`.font(.lead)`, or a modifier of `Text`. Every role is built on a system text style, so it follows the person's text
size.

| Role | Value | What it is for | First user |
|---|---|---|---|
| `barAction()` | `fontWeight(.semibold)` | The word on the bar above the keyboard that puts the keyboard away. It keeps the font of its place. | `PrestoCVNext/DesignSystem/KeyboardDoneBar.swift` |
| `barStatus` | `.caption` | The line under the title of a bar, such as the save status under the open CV's name. | `PrestoCVNext/DesignSystem/SaveStatusTitle.swift` |
| `barTitle` | `.subheadline.weight(.semibold)` | The title of a bar that shows a line under it, such as the open CV's name over its save status. | `PrestoCVNext/DesignSystem/SaveStatusTitle.swift` |
| `bodyText` | `.body` | Running text that a screen sets by name, such as the person's own value in a row of the import review. | `PrestoCVNext/DesignSystem/ListRow.swift` |
| `code` | `.footnote.monospaced()` | Text a person may read out or copy letter by letter: an error code, a file for support. | `PrestoCVNext/Features/Settings/DiagnosticsView.swift` |
| `detail` | `.subheadline` | The line under a title: a detail, the second line of a row, the label over a field. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `figure()` | `monospacedDigit()` | A number whose digits must not shift as it changes or lines up with others, such as a price. It keeps the font of its place. | `PrestoCVNext/DesignSystem/PriceCapsule.swift` |
| `groupLabel` | `.subheadline.weight(.semibold)` | The label of a group of choices. | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `lead` | `.headline` | The first line of a block: the name on a notice, the title over a detail line. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `note` | `.footnote` | Small print: a footer, a note under a field, the last line of a row. | `PrestoCVNext/DesignSystem/ListRow.swift` |
| `noteStrong` | `.footnote.weight(.semibold)` | Small print that must stand out: a small label over a value, a small symbol. | `PrestoCVNext/DesignSystem/OverlayIconButton.swift` |
| `rowMark` | `.title3` | The mark in front of something the person can take, such as a phrase for the CV. | `PrestoCVNext/DesignSystem/StateMark.swift` |
| `screenTitle` | `.title2.bold()` | The title of a screen that has no title in its bar, such as an empty state. | `PrestoCVNext/DesignSystem/ScreenTitle.swift` |
| `sectionTitle` | `.title3.bold()` | The heading of a part of a long page. | `PrestoCVNext/Features/Shell/LegacyImportReportView.swift` |

`bodyText` is not the default of text with no font modifier. Such text takes the system's default.

`figure()` and `barAction()` are not fonts. Each is a modifier of `Text` that keeps the font of its place.

## Colour roles

Homes: `PrestoCVNext/DesignSystem/Colours.swift` and `PrestoCVNext/DesignSystem/FilledControl.swift`. A row names a
static of `Color`. A screen writes it inside a colour call, as in `.foregroundStyle(.statusProblem)` and
`.tint(.destructiveFill)`, or as `Color.filledControl`. A role is named for what it marks, never for its hue.

| Role | Colour set or system colour | Light | Dark | Light with more contrast | Dark with more contrast | First user |
|---|---|---|---|---|---|---|
| `accentWash` | `AccentWashFill` | `#E0F2F0` | `#12332F` | — | — | `PrestoCVNext/DesignSystem/SelectionWash.swift` |
| `addMark` | `PositiveMarkColor` | `#248A3D` | `#30D158` | — | — | `PrestoCVNext/DesignSystem/RowSign.swift` |
| `amberTile` | `AmberTileFill` | `#A67C00` | `#A67C00` | `#A67C00` | `#A67C00` | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `azureTile` | `AzureTileFill` | `#0071E3` | `#0071E3` | `#0071E3` | `#0071E3` | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `borderedLabel` | `BorderedLabelText` | `#006A5E` | `#00DAC3` | `#00574D` | `#54DFCB` | `PrestoCVNext/DesignSystem/ActionButton.swift` |
| `borderedRemovalLabel` | `RemovalLabelText` | `#C00012` | `#FF8A8A` | `#9B000E` | `#FFADAB` | `PrestoCVNext/DesignSystem/ActionButton.swift` |
| `brand` | `BrandFill` | `#0E3B34` | `#0A2925` | — | — | `PrestoCVNext/DesignSystem/FirstRunHeader.swift` |
| `cardGround` | the system's ground of a row of a grouped list | — | — | — | — | `PrestoCVNext/DesignSystem/Card.swift` |
| `chipFill` | `ChipGround` | `#EFEFF0` | `#323236` | — | — | `PrestoCVNext/DesignSystem/Chip.swift` |
| `chipInk` | the system's primary colour | — | — | — | — | `PrestoCVNext/DesignSystem/Chip.swift` |
| `chipLevelInk` | `ChipLevelText` | `#636366` | `#AEAEB2` | — | — | `PrestoCVNext/DesignSystem/Chip.swift` |
| `cyanTile` | `CyanTileFill` | `#0079A6` | `#0079A6` | `#0079A6` | `#0079A6` | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `destructiveFill` | the system's red | — | — | — | — | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `filledControl` | `FilledControlFill` | `#008575` | `#008575` | `#008575` | `#008575` | `PrestoCVNext/Platform/EditRowsButton.swift` |
| `gapFill` | `PhraseGapGround` | `#FFEAD8` | `#4E3622` | — | — | `PrestoCVNext/DesignSystem/ProposalRow.swift` |
| `gapInk` | `PhraseGapText` | `#9A4A00` | `#FFB46B` | — | — | `PrestoCVNext/DesignSystem/ProposalRow.swift` |
| `greenTile` | `GreenTileFill` | `#248A3D` | `#248A3D` | `#248A3D` | `#248A3D` | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `greyTile` | `GreyTileFill` | `#7C7C80` | `#7C7C80` | `#7C7C80` | `#7C7C80` | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `inkTile` | `InkTileFill` | `#1C1C1E` | `#48484A` | — | — | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `irisTile` | `IrisTileFill` | `#6155F5` | `#6155F5` | `#6155F5` | `#6155F5` | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `keyboardDone` | `BorderedLabelText` | `#006A5E` | `#00DAC3` | `#00574D` | `#54DFCB` | `PrestoCVNext/DesignSystem/KeyboardDoneBar.swift` |
| `mintTile` | `MintTileFill` | `#00806E` | `#00806E` | `#00806E` | `#00806E` | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `paper` | the system's white, in both modes | — | — | — | — | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `pasteButton` | `PasteButtonFill` | `#6C6C74` | `#3A3A3C` | — | — | `PrestoCVNext/DesignSystem/Surfaces.swift` |
| `pinkTile` | `PinkTileFill` | `#E0245E` | `#E0245E` | `#E0245E` | `#E0245E` | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `plainCardGround` | the system's raised grey on a plain ground | — | — | — | — | `PrestoCVNext/DesignSystem/Card.swift` |
| `problemTile` | `ProblemTileFill` | `#FF383C` | `#FF383C` | `#FF383C` | `#FF383C` | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `removalMark` | `RemovalLabelText` | `#C00012` | `#FF8A8A` | `#9B000E` | `#FFADAB` | `PrestoCVNext/DesignSystem/RowSign.swift` |
| `savedMark` | `PositiveMarkColor` | `#248A3D` | `#30D158` | — | — | `PrestoCVNext/DesignSystem/SaveStatusTitle.swift` |
| `startSymbol` | `AccentColor` | `#008575` | `#00DAC3` | `#008575` | `#54DFCB` | `PrestoCVNext/Features/Shell/ShellView.swift` |
| `statusCaution` | `CautionMarkColor` | `#DB6700` | `#FF9230` | — | — | `PrestoCVNext/DesignSystem/Tone.swift` |
| `statusProblem` | the system's red | — | — | — | — | `PrestoCVNext/DesignSystem/FieldNote.swift` |
| `swipeFill` | `SwipeActionColor` | `#008575` | `#008575` | `#008575` | `#008575` | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `tileSymbol` | the system's white | — | — | — | — | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `violetTile` | `VioletTileFill` | `#A93BC9` | `#A93BC9` | `#A93BC9` | `#A93BC9` | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `waitingInk` | `WaitingText` | `#9A4A00` | `#FFB46B` | — | — | `PrestoCVNext/DesignSystem/ChatBubble.swift` |
| `warningTile` | `WarningTileFill` | `#DB6700` | `#DB6700` | `#DB6700` | `#DB6700` | `PrestoCVNext/DesignSystem/SymbolTile.swift` |

A hex cell is the value the app shows in that appearance. A colour set with one value shows it in every appearance, so
its row holds that value four times: the set has one value on purpose, and `oneValue` of
`docs/design/contrast-pairs.json` gives the reason. A dash stands where a set with a light and a dark value has none
for more contrast, and in the row of a colour that the system chooses.

What each role marks:

- `accentWash`: the ground of the selected row of a list beside its page, such as the open CV in an iPad's sidebar: a light
  wash of the accent, on which every line of the row is in the colour of text.
- `addMark`: the sign of a row that adds an entry, a plus in a circle. A green deeper than the system's, so that it
  reaches 3:1 on a row in light, where the system's green reaches 2.22:1 on white.
- `azureTile`: the tile of a row in azure, such as the scan among the ways to start: a deep azure, deeper than the
  system's blue, in every appearance, on which the white symbol reads. The colours of a row's tile tell its rows apart,
  as the tiles of the system's Settings do, so their roles are named for their hue.
- `borderedLabel`: the label of a standard `ActionButton` and the price of a tip on its capsule: the accent, deep
  enough in light to reach 4.5:1 on the system's grey fill, where the accent reaches 3.40:1 to 3.96:1. In dark it is
  the accent.
- `borderedRemovalLabel`: the label of a destructive `ActionButton`, and the words of a row that removes: a red that
  reaches 4.5:1 on every fill and row they stand on, where the system's red reaches 2.66:1 to 4.40:1.
- `brand`: the ground of the welcome of the first run, the deep green of the brand, on which white words read.
- `cardGround`: the ground of a card that stands on the grey of a grouped list or form, such as a notice: the ground
  of the list's own rows, white or the system's dark grey, lighter in a sheet. A card in a section of its own reads
  as that section.
- `chipFill`: the ground of a chip, such as a skill in the editor: the grey of the system's quiet fill on a row
  (its tertiary fill), as one value for each mode, so that the pairs of the chip are computed.
- `chipInk`: the words of a chip and the plus of the chip that adds one: the system's primary colour.
- `chipLevelInk`: the level of a skill after its name on its chip, "4/5": a grey deeper than the system's secondary,
  which reaches 3.3:1 on the chip, so that the level, which is text, reaches 4.5:1. The chat
  says in it that a question was passed over.
- `cyanTile`: the tile of the header of the profiles in the editor: a deep cyan, in every appearance, on which the white
  symbol reads.
- `destructiveFill`: the fill of a swipe action that removes what the person made. The system draws its symbol in
  white.
- `filledControl`: the fill of a filled control: the main button of a bar and the preferred `ActionButton`. It is one
  deep value in every appearance, so that the system's white label reads on it.
- `gapFill`: the ground of the word that stands in the gap of a phrase, such as "how many?": a light amber, which says
  that a value of the person's goes there. The word says it too, so the colour is never alone.
- `gapInk`: that word, on `gapFill`: a deep amber that reaches 4.5:1 on it, where the amber of `statusCaution` does not.
- `greenTile`: the tile of the header of the languages in the editor: a deep green, in every appearance, on which the
  white symbol reads.
- `greyTile`: the tile of a row in grey, such as the blank CV among the ways to start, in every appearance, on which
  the white symbol reads.
- `inkTile`: the tile of the source code in the settings, near black, and a lighter grey in dark mode, where the row
  itself is near black. The white symbol reads on it; the edge of the tile stays faint on a dark row, as in the
  system's Settings, and the words of the row say what it is.
- `irisTile`: the tile of the header of the summary in the editor: a deep blue violet, in every appearance, on which the
  white symbol reads.
- `keyboardDone`: the Done of the bar above the keyboard, in the deep accent of `borderedLabel`: the accent itself
  reaches 4.28:1 on that bar in light.
- `mintTile`: the tile of the header of the certifications in the editor: a deep mint, in every appearance, on which the
  white symbol reads.
- `pasteButton`: the fill of the system's paste button, a second action beside a main one in a bar: a quiet grey, on
  which the system's white words read.
- `pinkTile`: the tile of the header of the interests in the editor: a deep pink, in every appearance, on which the
  white symbol reads.
- `plainCardGround`: the ground of a card that stands on the plain ground of a screen alone, such as a notice of the
  empty list: the system's raised grey, as white would not show on white.
- `problemTile`: the tile of a notice of something that went wrong: the system's red of light mode, in every
  appearance, on which the white symbol reads.
- `removalMark`: the bin of a row that removes an entry. The row colours its words only, and a row of a form draws
  the icon of a label in the tint, so the bin takes the red of the words itself.
- `savedMark`: the mark of work the store holds, the tick beside "Saved on this device" in the editor's bar. The same
  green as `addMark`, on the bar.
- `startSymbol`: the symbol of a bar's button that starts something new, such as the plus of the list: the accent, which
  the system does not give to the symbols of a bar by itself.
- `statusCaution`: the mark of something that works and lacks a part, such as a CV whose import left details out. An
  amber deeper than the system's orange in light, where the system's reaches 2.31:1 on a row, and the system's orange
  in dark.
- `statusProblem`: the mark of something that went wrong: a field that cannot be read, a share that did not go
  through.
- `swipeFill`: the fill of a swipe action that does not remove, such as Duplicate in the CV list. It is one deep value
  in every appearance, so that the system's white symbol reads on it.
- `tileSymbol`: the symbol on a tile, white on every tile colour; also the white words of the welcome on the brand's
  green, and the lines of its covers.
- `violetTile`: the tile of the header of the skills in the editor, and of LinkedIn's archive on the import: a deep
  violet, in every appearance, on which the white symbol reads.
- `waitingInk`: the words that say something of the person's waits for them, such as an answer to write again under its
  bubble in the coach's chat: an amber deep enough to reach 4.5:1 on the ground of a form.
- `warningTile`: the tile of a notice of something that works and lacks a part: a deeper orange than the system's, in
  every appearance, on which the white symbol reads (the system's orange reaches 2.31:1).

A screen may write these without a role: the system's own styles (`.primary`, `.secondary`, `.tertiary`, `.tint`,
`.background`, `.bar`), `Color.primary`, `Color.secondary` and `Color.clear`. The accent is the colour set
`AccentColor`, the accent of the whole build. A screen reaches it as `.tint`, and it marks only what acts
(`AccentOnActionsTests`).

### Colour sets with no reader yet

Every colour set of `PrestoCV/Assets.xcassets` has a role that reads it, or an entry in
`docs/design/look-pending.json` with the issue that will give it one (`AssetSymbolClashTests`). A bullet below names
each set that has such an entry, and no other (`LedgerTests`): the pull request that gives a set its role also
removes its bullet.

No set has such an entry today.

## Symbols

Home: `PrestoCVNext/DesignSystem/Symbols.swift`. A row names a case of `Symbol`: what a symbol says in the app. The
name of the system's symbol is written once, in that file. A screen writes `Image(symbol: .add)`,
`Label("key", symbol: .delete)` or `Button("key", symbol: .moveUp) { … }`, or hands the role to a component.

| Role | System symbol | First user |
|---|---|---|
| `add` | `plus` | `PrestoCVNext/Features/Shell/ShellView.swift` |
| `addEntry` | `plus.circle.fill` | `PrestoCVNext/DesignSystem/RowSign.swift` |
| `advice` | `exclamationmark.circle` | `PrestoCVNext/Features/Export/MissingFieldsView.swift` |
| `alert` | `exclamationmark.triangle` | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `archive` | `doc.zipper` | `PrestoCVNext/Features/Import/ImportWay.swift` |
| `caution` | `exclamationmark.circle` | `PrestoCVNext/DesignSystem/Tone.swift` |
| `certificationsSection` | `rosette` | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `changeText` | `pencil` | `PrestoCVNext/DesignSystem/ProposalCard.swift` |
| `clearSearch` | `xmark.circle.fill` | `PrestoCVNext/DesignSystem/SearchPill.swift` |
| `close` | `xmark` | `PrestoCVNext/DesignSystem/SheetBar.swift` |
| `coach` | `text.bubble.fill` | `PrestoCVNext/Features/FirstRun/StartChoicesView.swift` |
| `confirm` | `checkmark` | `PrestoCVNext/DesignSystem/SheetBar.swift` |
| `copied` | `checkmark` | `PrestoCVNext/Features/Import/ImportSupportSheet.swift` |
| `copy` | `doc.on.doc` | `PrestoCVNext/Features/Import/ImportSupportSheet.swift` |
| `corrections` | `text.badge.checkmark` | `PrestoCVNext/Features/Editor/CorrectionsCardSection.swift` |
| `delete` | `trash` | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `designsFonts` | `doc.richtext` | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `diagnostics` | `stethoscope` | `PrestoCVNext/Features/Settings/SettingsView.swift` |
| `document` | `doc.text` | `PrestoCVNext/Features/Shell/DetailPlaceholderView.swift` |
| `done` | `checkmark.circle.fill` | `PrestoCVNext/Features/Settings/TipJarView.swift` |
| `duplicate` | `plus.square.on.square` | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `edit` | `square.and.pencil` | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `educationSection` | `graduationcap.fill` | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `email` | `envelope.fill` | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `example` | `doc.richtext` | `PrestoCVNext/Features/FirstRun/StartChoicesView.swift` |
| `expand` | `arrow.up.left.and.arrow.down.right` | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `experienceSection` | `briefcase.fill` | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `export` | `square.and.arrow.up` | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `file` | `doc` | `PrestoCVNext/Features/Import/ImportWay.swift` |
| `importCV` | `doc.on.clipboard` | `PrestoCVNext/Features/FirstRun/StartChoicesView.swift` |
| `information` | `info.circle.fill` | `PrestoCVNext/DesignSystem/Tone.swift` |
| `interestsSection` | `puzzlepiece.fill` | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `language` | `globe` | `PrestoCVNext/Features/Export/HeadingsLanguageLine.swift` |
| `languagesSection` | `character.bubble.fill` | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `largeTip` | `star.fill` | `PrestoCVNext/Features/Settings/TipJarView.swift` |
| `licences` | `doc.text.fill` | `PrestoCVNext/Features/Settings/SettingsView.swift` |
| `location` | `mappin.and.ellipse` | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `mediumTip` | `gift.fill` | `PrestoCVNext/Features/Settings/TipJarView.swift` |
| `missingDocument` | `doc.questionmark` | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `moreActions` | `ellipsis` | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `moveDown` | `arrow.down` | `PrestoCVNext/Features/Editor/RowsSection.swift` |
| `moveUp` | `arrow.up` | `PrestoCVNext/Features/Editor/RowsSection.swift` |
| `newDocument` | `doc.badge.plus` | `PrestoCVNext/Features/FirstRun/StartChoicesView.swift` |
| `notTaken` | `circle` | `PrestoCVNext/DesignSystem/StateMark.swift` |
| `opensMenu` | `chevron.up.chevron.down` | `PrestoCVNext/DesignSystem/ValueMenu.swift` |
| `opensOutside` | `arrow.up.right` | `PrestoCVNext/DesignSystem/LinkRow.swift` |
| `opensPage` | `chevron.right` | `PrestoCVNext/DesignSystem/PageRow.swift` |
| `phone` | `phone.fill` | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `preview` | `doc.text.magnifyingglass` | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `privacy` | `hand.raised.fill` | `PrestoCVNext/Features/Settings/SettingsView.swift` |
| `profilesSection` | `link` | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `readyPhrases` | `checklist` | `PrestoCVNext/Features/Editor/ReadyLinesCardSection.swift` |
| `rename` | `pencil` | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `reorder` | `arrow.up.arrow.down` | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `samplePage` | `doc` | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `saving` | `arrow.triangle.2.circlepath` | `PrestoCVNext/DesignSystem/SaveStatusTitle.swift` |
| `scan` | `doc.viewfinder` | `PrestoCVNext/Features/FirstRun/StartChoicesView.swift` |
| `search` | `magnifyingglass` | `PrestoCVNext/DesignSystem/SearchPill.swift` |
| `selected` | `checkmark` | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `selectedBadge` | `checkmark.circle.fill` | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `send` | `arrow.up` | `PrestoCVNext/DesignSystem/ChatSendButton.swift` |
| `settings` | `gearshape` | `PrestoCVNext/Features/Shell/ShellView.swift` |
| `share` | `square.and.arrow.up` | `PrestoCVNext/Features/Export/ExportSheetView.swift` |
| `showsMore` | `chevron.down` | `PrestoCVNext/DesignSystem/MoreRow.swift` |
| `skillsSection` | `star.fill` | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `smallTip` | `cup.and.saucer.fill` | `PrestoCVNext/Features/Settings/TipJarView.swift` |
| `sourceCode` | `chevron.left.forwardslash.chevron.right` | `PrestoCVNext/Features/Settings/SettingsView.swift` |
| `summarySection` | `text.alignleft` | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `support` | `envelope.fill` | `PrestoCVNext/Features/Settings/SettingsView.swift` |
| `tips` | `heart.fill` | `PrestoCVNext/Features/Settings/SettingsView.swift` |
| `toCheck` | `exclamationmark.circle.fill` | `PrestoCVNext/DesignSystem/ReviewRow.swift` |
| `undo` | `arrow.uturn.backward` | `PrestoCVNext/Features/Editor/ReadyLinesPageView.swift` |
| `waits` | `circle.dashed` | `PrestoCVNext/DesignSystem/StateMark.swift` |

Two roles may show the same symbol today and part later. `export` and `share` are apart: the editor's button opens the
export sheet, the sheet's button hands the file to the system. `caution` shows the symbol of `advice`: the tone of
something that works and lacks a part, and the note of a field a reader would look for, say the same kind of thing
(#702); `problem` keeps the triangle of `alert`.

## Contrast

A pair is a colour and the ground it is drawn on, where the app chooses at least one of the two. Text needs a contrast
of 4.5:1 with its ground. A symbol or large text needs 3:1. `ContrastPairsTests` computes each pair from the colour
sets, in each appearance both of its colours have, and compares the cells of this table with what it computes. The
pairs are listed in `docs/design/contrast-pairs.json`.

| Pair | Where | Floor | Light | Dark | Light with more contrast | Dark with more contrast | State |
|---|---|---|---|---|---|---|---|
| `accentSymbolOnBar` | The plus that starts a CV, in the bar of the list. | 3 | 4.08 | 9.57 | — | — | passes |
| `accentTextOnKeyboardBar` | The Done of the keyboard bar in the editor. | 4.5 | 6.12 | 8.33 | — | — | passes |
| `accentTextOnRaisedRow` | Text in the tint on a row of a sheet or on a card, such as the words of a row that acts on the support page. | 4.5 | 4.55 | 7.84 | — | — | passes |
| `accentTextOnRow` | Text in the tint on a row, such as the tick of the chosen item in the look picker at the largest text sizes. | 4.5 | 4.55 | 9.57 | — | — | passes |
| `accentTileOnPlainCard` | The accent tile of a row in a card on the plain ground of a screen alone, such as the import among the ways to start. | 3 | 4.08 | 3.74 | — | — | passes |
| `accentTileOnRow` | The accent tile of the row that chooses a PDF on the import. | 3 | 4.55 | 3.74 | — | — | passes |
| `addMarkOnRow` | The plus of the row that adds an entry in the editor. | 3 | 4.40 | 8.42 | — | — | passes |
| `amberTileOnRaisedRow` | The amber tile of the large tip, on a row of the settings sheet. | 3 | 3.82 | 3.65 | — | — | passes |
| `azureTileOnCard` | The azure tile of a notice that informs, on a card on the grey of a list, and of a run in the diagnostics. | 3 | 4.70 | 3.62 | — | — | passes |
| `azureTileOnPlainCard` | The azure tile of a row in a card on the plain ground of a screen alone, such as the scan among the ways to start. | 3 | 4.21 | 3.62 | — | — | passes |
| `borderedLabelInRow` | The label of a standard `ActionButton` inside a row of a list, as in the notice of a CV kept unsaved. | 4.5 | 5.37 | 6.47 | — | — | passes |
| `borderedLabelOnGround` | The label of a standard `ActionButton` on the ground of a form, as in a notice of the editor. | 4.5 | 4.86 | 8.49 | — | — | passes |
| `borderedLabelOnWhite` | The label of a standard `ActionButton` on a plain ground, as on the first run. | 4.5 | 5.37 | 8.49 | — | — | passes |
| `cautionMark` | The mark of a CV in the list whose import left details out. | 3 | 3.53 | 7.62 | — | — | passes |
| `cautionMarkOnAccentWash` | The mark of a CV whose import left details out, on the selected row of the list beside the editor. | 3 | 3.05 | 6.11 | — | — | passes |
| `cautionMarkOnRaisedRow` | The mark of a value to check, on a row of the sheet of the import's review. | 3 | 3.53 | 6.24 | — | — | passes |
| `chatSkipped` | That a question of the coach's chat was passed over, on the ground of the chat. | 4.5 | 5.37 | 9.50 | — | — | passes |
| `chipAddSymbol` | The plus of the chip that adds a skill or an interest in the editor, on the chip's ground. | 3 | 18.27 | 12.76 | — | — | passes |
| `chipLevel` | The level of a skill after its name on its chip in the editor. | 4.5 | 5.21 | 5.77 | — | — | passes |
| `chipWords` | The words of a chip, such as a skill in the editor. | 4.5 | 18.27 | 12.76 | — | — | passes |
| `chosenBadgeOnPage` | The circle that marks the chosen design on its sample page. | 3 | 4.55 | 4.55 | 4.55 | 4.55 | passes |
| `chosenBadgeTick` | The tick in the circle that marks the chosen design in the look picker. | 3 | 4.55 | 4.55 | 4.55 | 4.55 | passes |
| `chosenTileRing` | The ring of the chosen card in the look picker, on the card of the export sheet. | 3 | 4.55 | 7.84 | — | — | passes |
| `cyanTileOnFormGround` | The tile of the header of the profiles in the editor, on the grey of the form. | 3 | 4.39 | 4.29 | — | — | passes |
| `dismissSymbolOnCard` | The X that hides a notice card, on its round backing. | 3 | 4.10 | 6.07 | — | — | passes |
| `doneOnAccent` | The Done of a sheet's bar, which the system fills with the tint. | 4.5 | 4.55 | 4.55 | 4.55 | 4.55 | passes |
| `filledLabel` | The label of a preferred `ActionButton` and of the main button of a bar. | 4.5 | 4.55 | 4.55 | 4.55 | 4.55 | passes |
| `gapWord` | The word in the gap of a phrase, such as "how many?". | 4.5 | 5.37 | 6.40 | — | — | passes |
| `gapWordStandsOut` | The gap of a phrase, whose word shows where the value goes. | 3 | 5.37 | 6.40 | — | — | passes |
| `greenTileOnFormGround` | The tile of the header of the languages in the editor, on the grey of the form. | 3 | 3.94 | 4.78 | — | — | passes |
| `greyTileOnPlainCard` | The grey tile of a row in a card on the plain ground of a screen alone, such as the blank CV among the ways to start. | 3 | 3.73 | 4.09 | — | — | passes |
| `greyTileOnRow` | The grey tile of a row of a list, such as a notice among the licences. | 3 | 4.16 | 4.09 | — | — | passes |
| `irisTileOnFormGround` | The tile of the header of the summary in the editor, on the grey of the form. | 3 | 4.56 | 4.13 | — | — | passes |
| `labelOnAccentWash` | The lines of the selected row of the list beside the editor; what the person answered in the chat, and a chosen quick answer. | 4.5 | 18.13 | 13.63 | — | — | passes |
| `mintTileOnFormGround` | The tile of the header of the certifications in the editor, on the grey of the form. | 3 | 4.36 | 4.31 | — | — | passes |
| `pasteLabel` | The words of the system's paste button. | 4.5 | 5.20 | 11.35 | — | — | passes |
| `pinkTileOnFormGround` | The tile of the header of the interests in the editor, on the grey of the form. | 3 | 4.11 | 4.58 | — | — | passes |
| `priceOnCapsule` | The price of a tip on its grey capsule, the same deep teal on grey as a bordered button. | 4.5 | 5.67 | 5.99 | — | — | passes |
| `problemMark` | The mark of a note under a field and of a share that failed. | 3 | 3.57 | 4.96 | — | — | passes |
| `problemTileOnCard` | The red tile of a notice card on the grey of a list or a form. | 3 | 3.57 | 4.77 | — | — | passes |
| `problemTileOnPlainCard` | The red tile of a notice card on the plain ground of a screen alone, such as the empty list. | 3 | 3.20 | 4.77 | — | — | passes |
| `removalBorderedLabel` | The label of a destructive `ActionButton`, as in the notice of a conflict in the editor. | 4.5 | 4.82 | 6.65 | — | — | passes |
| `removalBorderedLabelInRow` | The label of a destructive `ActionButton` inside a row of a list. | 4.5 | 5.33 | 5.07 | — | — | passes |
| `removalBorderedLabelOnBar` | The button that removes the old copies, in the bar of the report of the old app's data. | 4.5 | 6.30 | 8.07 | — | — | passes |
| `removalBorderedLabelOnWhite` | The label of a destructive `ActionButton` on a plain ground. | 4.5 | 5.33 | 6.65 | — | — | passes |
| `removalMarkOnRow` | The bin of the row that removes an entry in the editor. | 3 | 6.46 | 7.50 | — | — | passes |
| `removalRowWords` | The red words of a row that removes: the row that removes an entry, and the row that clears the record on the support page. | 4.5 | 6.46 | 7.50 | — | — | passes |
| `removalSwipeSymbol` | The symbol of a swipe action that removes. | 3 | 3.57 | 3.43 | — | — | passes |
| `savedMarkOnBar` | The tick beside "Saved on this device" in the editor's bar. | 3 | 3.94 | 8.42 | — | — | passes |
| `savedMarkOnRow` | The tick of a phrase that is in the CV, on a row. | 3 | 4.40 | 8.42 | — | — | passes |
| `swipeSymbol` | The symbol of a swipe action that does not remove, such as Duplicate in the CV list. | 3 | 4.55 | 4.55 | 4.55 | 4.55 | passes |
| `violetTileOnFormGround` | The tile of the header of the skills in the editor, on the grey of the form. | 3 | 4.53 | 4.16 | — | — | passes |
| `violetTileOnRow` | The violet tile of the row of LinkedIn's archive on the import. | 3 | 5.05 | 3.37 | — | — | passes |
| `waitingAnswer` | That an answer waits to be written in the CV's language, on the ground of the coach's chat. | 4.5 | 5.61 | 11.99 | — | — | passes |
| `warningTileOnCard` | The orange tile of a notice card on the grey of a list or a form. | 3 | 3.53 | 4.82 | — | — | passes |
| `warningTileOnPlainCard` | The orange tile of a notice card on the plain ground of a screen alone, such as the empty list. | 3 | 3.16 | 4.82 | — | — | passes |
| `whiteOnAmberTile` | The white symbol on the amber tile of the large tip. | 3 | 3.82 | 3.82 | 3.82 | 3.82 | passes |
| `whiteOnAzureTile` | The white symbol on the azure tile of a row. | 3 | 4.70 | 4.70 | 4.70 | 4.70 | passes |
| `whiteOnBrand` | The words of the welcome on the brand's green. | 4.5 | 12.40 | 15.48 | — | — | passes |
| `whiteOnCyanTile` | The white symbol on the tile of the header of the profiles in the editor. | 3 | 4.90 | 4.90 | 4.90 | 4.90 | passes |
| `whiteOnGreenTile` | The white symbol on the tile of the header of the languages in the editor. | 3 | 4.40 | 4.40 | 4.40 | 4.40 | passes |
| `whiteOnGreyTile` | The white symbol on the grey tile of a row. | 3 | 4.16 | 4.16 | 4.16 | 4.16 | passes |
| `whiteOnInkTile` | The white symbol on the tile of the source code. | 3 | 17.01 | 9.12 | — | — | passes |
| `whiteOnIrisTile` | The white symbol on the tile of the header of the summary in the editor. | 3 | 5.09 | 5.09 | 5.09 | 5.09 | passes |
| `whiteOnMintTile` | The white symbol on the tile of the header of the certifications in the editor. | 3 | 4.87 | 4.87 | 4.87 | 4.87 | passes |
| `whiteOnPinkTile` | The white symbol on the tile of the header of the interests in the editor. | 3 | 4.58 | 4.58 | 4.58 | 4.58 | passes |
| `whiteOnProblemTile` | The white symbol on the tile of a notice of something that went wrong. | 3 | 3.57 | 3.57 | 3.57 | 3.57 | passes |
| `whiteOnVioletTile` | The white symbol on the tile of the header of the skills in the editor, and of LinkedIn's archive on the import. | 3 | 5.05 | 5.05 | 5.05 | 5.05 | passes |
| `whiteOnWarningTile` | The white symbol on the tile of a notice of something that works and lacks a part. | 3 | 3.53 | 3.53 | 3.53 | 3.53 | passes |

A pending pair is known to fail; its issue fixes it, and the check fails the day the pair passes while it is still
listed.

A pair names at most one colour role (`role` in the data file), and every role is named by a pair. The pairs of a
notice card name their roles by kind: the white symbol on a tile names `tileSymbol`, a tile on the card's ground names
the tile's role, a tile on the plain ground names `plainCardGround`, and the X that hides a card names `cardGround`,
on which its backing lies.

How to read the cells:

- A ratio has two decimals. `4.55` means 4.55:1.
- A dash stands where the pair is not computed. A colour of the system with a light and a dark value is measured in
  those appearances only.
- The cells of a pair are the appearances that both of its colours have, and a colour with one value has all four.
  White on `FilledControlFill` has four cells: the system's white and the colour set both have one value (`oneValue`
  of the data file gives the set's reason). A pair with a colour of the system that has a light and a dark value has
  those two cells.

The values of the system's colours are not read from the system. They were measured on pictures of the screen walk
([docs/ci.md, "The screen walk"](../ci.md#the-screen-walk)), and `docs/design/contrast-pairs.json` holds them, each
with the stop it was measured on (`from`), such as `03f-editor-keyboard` for the bar over the keyboard. A new release of
the system may draw another red, another orange or another fill. Then the values are measured again, and the check says
which pair moved under its floor.

The table has limits:

- It lists the pairs the app shows today. A ticket that puts a colour on a new ground adds the pair. Text in the
  accent straight on the grey ground of a form would reach 4.08:1 in light, under the floor for text.
- A bordered button has one fill on a plain ground, another on the ground of a form, inside a row of a list and in the
  bar at the foot of the report of the old app's data. In dark the fill in a row is the lightest, `#39393D`; the label
  roles have a pair on each. On a sheet the fill was not measured apart from a row's.
- The red words of a row that removes are text, so their floor is 4.5:1, while the red bin on the same row is a
  symbol with the floor 3:1. The two pairs have the same colours and different floors.
- A colour put on a ground that has no pair: the check asks one pair for each role, not one for each ground, so
  `statusProblem` put on a card passes.
- The system draws some text in its own colours, and the table does not hold it, because the app chooses neither
  colour: the semantic styles (`.secondary`, `.tertiary`) and the title of a swipe action. On pictures of the screens,
  a footer in `.secondary` on white reaches 3.44:1 in light (5.94:1 in dark), and the title of a swipe action, the
  system's grey under the circle (`02b-list-swipe-trailing`), 3.29:1 on the light ground of a list (6.36:1 in dark).

## Tokens

Home: `PrestoCVNext/DesignSystem/Tokens.swift`. A token is a number with a name. A screen writes no number of its own
other than 0 and 1: it names a token. The row of an enum says what its tokens measure.

| Token | Value | What it is for | First user |
|---|---|---|---|
| `ButtonBorderShape.action` | `.roundedRectangle(radius: CornerRadius.control)` | The shape of a large button of the app and of the system's paste button beside it. | `PrestoCVNext/DesignSystem/ActionButton.swift` |
| `ChatBubbleSize` | — | A message of a chat and the quick answers under it. | `PrestoCVNext/DesignSystem/ChatBubble.swift` |
| `ChatBubbleSize.inset` | 14 | The room at each side of the words. | `PrestoCVNext/DesignSystem/ChatBubble.swift` |
| `ChatBubbleSize.widest` | 272 | The widest a message grows at the regular text sizes. | `PrestoCVNext/DesignSystem/ChatBubble.swift` |
| `ChatInputBarSize` | — | The bar where the person writes in a chat. | `PrestoCVNext/DesignSystem/ChatInputBar.swift` |
| `ChatInputBarSize.lines` | 1 to 5 | The lines the field grows to before it scrolls. | `PrestoCVNext/DesignSystem/ChatInputBar.swift` |
| `ChatInputBarSize.send` | 36 | The round button that sends, inside a full tap target. | `PrestoCVNext/DesignSystem/ChatSendButton.swift` |
| `ChipSize` | — | A chip of the approved designs: its capsule, and the room at each side of its words. Its tap target stays a full tap target. | `PrestoCVNext/DesignSystem/Chip.swift` |
| `ChipSize.height` | 32 | The height of the capsule at the default text size. It grows with the text. | `PrestoCVNext/DesignSystem/Chip.swift` |
| `ChipSize.inset` | 12 | The room at each side of the words. | `PrestoCVNext/DesignSystem/Chip.swift` |
| `CornerRadius` | — | The rounding of controls, boxes, cards, tiles and small pages. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `CornerRadius.box` | 12 | A box that holds content and is not a control, such as the ring around a chosen design. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `CornerRadius.bubble` | 20 | A message of a chat. | `PrestoCVNext/DesignSystem/ChatBubble.swift` |
| `CornerRadius.bubbleTail` | 6 | The corner of a message by the one who speaks. | `PrestoCVNext/DesignSystem/ChatBubble.swift` |
| `CornerRadius.card` | 26 | A card, such as a notice: the corner of the system's grouped sections, so that a card reads as one of them. | `PrestoCVNext/DesignSystem/Card.swift` |
| `CornerRadius.control` | 12 | A control, such as a large button. | `PrestoCVNext/DesignSystem/Tokens.swift` |
| `CornerRadius.openingTile` | 18 | The large tile that opens a page, such as the heart of the tip page. | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `CornerRadius.page` | 4 | A small page, such as a design's sample in the look picker or the preview of the PDF. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `CornerRadius.prominentTile` | 11 | The larger tile at the head of the one row that leads the others. | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `CornerRadius.tile` | 8 | A symbol tile at the head of a notice card, a row or a section. | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `EditorInset` | — | The room the system's text editor leaves around its text, as a field of several lines measures it. | `PrestoCVNext/DesignSystem/ParagraphField.swift` |
| `EditorInset.horizontal` | 5 | That room on the left and on the right. | `PrestoCVNext/DesignSystem/ParagraphField.swift` |
| `EditorInset.vertical` | 8 | That room above and under the text. | `PrestoCVNext/DesignSystem/ParagraphField.swift` |
| `FieldBox` | — | The box of a field inside a row that says something else. | `PrestoCVNext/DesignSystem/LabeledField.swift` |
| `FieldBox.inset` | 12 | The room at each side of its text. | `PrestoCVNext/DesignSystem/LabeledField.swift` |
| `IconSize` | — | The size of the symbol that opens a screen, at the default text size. | `PrestoCVNext/DesignSystem/Glyph.swift` |
| `IconSize.openingTile` | 38 | The symbol in the large tile that opens a page. | `PrestoCVNext/DesignSystem/Glyph.swift` |
| `IconSize.state` | 48 | A state screen: empty, failed. | `PrestoCVNext/DesignSystem/Glyph.swift` |
| `ImportBoxHeight` | — | The height of the box that holds the text of a CV to import, at the default text size. It grows with the text size. | `PrestoCVNext/DesignSystem/TextBox.swift` |
| `ImportBoxHeight.compact` | 220 | A narrow screen, such as an iPhone held upright. | `PrestoCVNext/DesignSystem/TextBox.swift` |
| `ImportBoxHeight.compactHeight` | 140 | A short screen, such as an iPhone on its side. | `PrestoCVNext/DesignSystem/TextBox.swift` |
| `ImportBoxHeight.maximumShare` | 0.6 | The largest share of the screen's height the box may take. | `PrestoCVNext/DesignSystem/TextBox.swift` |
| `ImportBoxHeight.regular` | 260 | A wide screen, such as an iPad's. | `PrestoCVNext/DesignSystem/TextBox.swift` |
| `InspectorColumn` | — | The column beside a page on a wide screen, such as the CV's page beside its form. | `PrestoCVNext/DesignSystem/InspectorPanel.swift` |
| `InspectorColumn.fits` | — | Whether a room holds the column beside its page: at least `InspectorColumn.minimumRoom` wide, and wider than tall. | `PrestoCVNext/DesignSystem/InspectorPanel.swift` |
| `InspectorColumn.minimumRoom` | 1120 | The least width of the room for the list, the page and the column together; with the list shown, the page keeps the width of an iPhone's. | `PrestoCVNext/DesignSystem/Tokens.swift` |
| `InspectorColumn.width` | 366 | The width of the column. | `PrestoCVNext/DesignSystem/InspectorPanel.swift` |
| `LookThumbnail` | — | The sample beside its name in a row of the look picker, at the accessibility text sizes. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `LookThumbnail.width` | 84 | The width of that sample. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `LookTile` | — | The narrowest a card of the look picker with a name may be, so that a design's name stays whole, and the page of a design in its card. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `LookTile.minimumWidth` | 96 | The least width of a design or font card. As a function of the text size it gives `usualSizeMinimumWidth` at the usual size or smaller. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `LookTile.pageWidth` | 52 | The width of a design's page in its card. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `LookTile.usualSizeMinimumWidth` | 83 | The least width of a design or font card at the usual text size or smaller. | `PrestoCVNext/DesignSystem/Tokens.swift` |
| `MiniButtonSize` | — | The capsule of a small button inside a row or a card. Its tap target stays a full one. | `PrestoCVNext/DesignSystem/MiniButton.swift` |
| `MiniButtonSize.height` | 34 | The smallest height of the capsule. | `PrestoCVNext/DesignSystem/MiniButton.swift` |
| `Opacity` | — | How much of a view shows when it is not at full strength. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `Opacity.flash` | 0.2 | The wash behind a field that lights up once: its text stays easy to read. | `PrestoCVNext/DesignSystem/Motion.swift` |
| `Opacity.replaced` | 0.4 | Content that is being made again, under the sign that it is. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `OverlayButton` | — | The round backing of a symbol button laid over content. Its tap target stays a full tap target. | `PrestoCVNext/DesignSystem/OverlayIconButton.swift` |
| `OverlayButton.diameter` | 28 | The width and the height of that backing. | `PrestoCVNext/DesignSystem/OverlayIconButton.swift` |
| `PageShape` | — | The shape of a page of the PDF. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `PageShape.a4` | 210 / 297 | The width of an A4 page over its height. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `ParagraphHeight` | — | The height of a field of several lines. | `PrestoCVNext/DesignSystem/ParagraphField.swift` |
| `ParagraphHeight.minimum` | 96 | The smallest height at the default text size, about four lines of body text. It grows with the text size. | `PrestoCVNext/DesignSystem/ParagraphField.swift` |
| `PreviewHeight` | — | The room the preview of the PDF takes in the export sheet, above the rest. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `PreviewHeight.share` | 0.25 | The share of the sheet's height. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `PriceCapsuleSize` | — | The grey capsule that holds a price at the end of a row; the row around it takes the tap. | `PrestoCVNext/DesignSystem/PriceCapsule.swift` |
| `PriceCapsuleSize.minimumHeight` | 34 | The smallest height of the capsule. | `PrestoCVNext/DesignSystem/PriceCapsule.swift` |
| `QuickPickSize` | — | A quick answer under the question of a chat. | `PrestoCVNext/DesignSystem/QuickPick.swift` |
| `QuickPickSize.height` | 38 | The height of its capsule at the default text size. | `PrestoCVNext/DesignSystem/QuickPick.swift` |
| `QuickPickSize.margin` | 3 | The room above and under its capsule, which keeps two picks apart at every text size. | `PrestoCVNext/DesignSystem/QuickPick.swift` |
| `ReadableWidth` | — | The width of a block of reading text. | `PrestoCVNext/DesignSystem/ReadableMargins.swift` |
| `ReadableWidth.maximum` | 560 | The widest such a block grows on a large screen. | `PrestoCVNext/DesignSystem/ReadableMargins.swift` |
| `SelectionRing` | — | The ring around the chosen item of the look picker. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `SelectionRing.gap` | 3 | The room between the ring and the sample. | `PrestoCVNext/DesignSystem/Tokens.swift` |
| `SelectionRing.outset` | `gap + width` (5) | How far the ring's outer edge stands from the sample. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `SelectionRing.width` | 2 | The thickness of the ring. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `Spacing` | — | The gaps between elements. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `Spacing.large` | 24 | The gap between the parts of a screen, and the inset of a screen that stands alone. | `PrestoCVNext/Features/Import/ImportingOverlay.swift` |
| `Spacing.medium` | 16 | The gap between blocks, and the inset of content. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `Spacing.small` | 8 | The gap between the lines or the parts of one block. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `Spacing.tight` | 4 | Two lines that read as one block, such as a title and the line under it. | `PrestoCVNext/DesignSystem/ChoiceRow.swift` |
| `StateMarkSize` | — | The column of the mark in front of something the person can take. | `PrestoCVNext/DesignSystem/StateMark.swift` |
| `StateMarkSize.width` | 24 | Its width at the default text size. It grows with the text. | `PrestoCVNext/DesignSystem/StateMark.swift` |
| `Swatch` | — | The round sample of a colour in the look picker. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `Swatch.diameter` | 44 | The width of the sample, as wide as a tap target. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `Swatch.ringRadius` | `diameter / 2 + SelectionRing.outset` (27) | The corner of the ring around a chosen colour, which is round as its sample. | `PrestoCVNext/DesignSystem/LookCard.swift` |
| `TapTarget` | — | The size a control needs to be easy to tap. | `PrestoCVNext/DesignSystem/ListRow.swift` |
| `TapTarget.minimumHeight` | 44 | The smallest height of a control. A control that is a symbol alone takes it as its width too. | `PrestoCVNext/DesignSystem/ListRow.swift` |
| `TileSide` | — | The side of a symbol tile at the default text size. The tile grows with the text. | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `TileSide.header` | 26 | A tile in front of the title of a section, such as a section of the editor. | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `TileSide.notice` | 30 | A tile at the head of a notice card, and the round backing of the card's dismiss button, which stands level with it. | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `TileSide.opening` | 72 | The tile that opens a page, over its title. | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `TileSide.prominent` | 40 | A tile at the head of the one row that leads the others, such as the coach's among the ways to start. | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `TileSide.row` | 32 | A tile at the head of a row, such as a way to start a CV. | `PrestoCVNext/DesignSystem/SymbolTile.swift` |

## Motion and surfaces

Homes: `PrestoCVNext/DesignSystem/Motion.swift` and `PrestoCVNext/DesignSystem/Surfaces.swift`; a card has its own,
`PrestoCVNext/DesignSystem/Card.swift`. A screen names an animation or a surface and never writes a curve, a duration,
a shadow, glass, a material, or the ground and the corner of a card.

| Name | Value | First user |
|---|---|---|
| `bounce(on:)` | A keyframe scale to 1.3 and back with a spring, once each time the count changes. When the person asked for less motion it stands still. | `PrestoCVNext/DesignSystem/BeatingHeart.swift` |
| `card()` | `padding(Spacing.medium)`, as wide as its column, on `cardGround` in a rectangle of `CornerRadius.card` with continuous corners; on the plain ground of a screen alone (`screenColumn(.standalone)`), on `plainCardGround`. In a list it fills its row, edge to edge (`listRowInsets`). A card, such as a notice. | `PrestoCVNext/DesignSystem/InlineNotice.swift` |
| `cutShortEdge()` | The lower edge of a scroll view that stands above a form and is given less height than its content needs: a fade of 56 points, or of a third of a short view, into `Color.groupedBackground`, gone at the end of the content, and a separator line under it. Content that fits shows neither. | `PrestoCVNext/Features/Editor/EditorNotices.swift` |
| `flash(on:)` | A wash of the tint at `Opacity.flash` behind a view, which fades once each time the count changes, so that the eye finds the view. When the person asked for less motion, a ring stands around the view for as long, with no fade. | `PrestoCVNext/Features/Editor/ReviewedPlace.swift` |
| `haptic(_:trigger:)` | `sensoryFeedback(_:trigger:)` with the feedback of the cue, each time the trigger changes; with a condition on the old and the new value, only when it holds. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `HapticCue` | An enum with one case for each haptic of the app. A screen names a cue and never the system's feedback. | `PrestoCVNext/DesignSystem/HapticCue.swift` |
| `HapticCue.addition` | `.impact(weight: .light)`. Something the person asked to add is there, such as a row of the editor. | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `HapticCue.removal` | `.impact(weight: .light)`. Something the person asked to remove is gone, such as a CV. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `HapticCue.success` | `.success`. A piece of work went through, such as a copy of a CV or a tip. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `heartbeat(while:)` | A keyframe scale that repeats every 2.4 seconds: a rest, a beat to 1.14 and a weaker one to 1.06. It rests while the condition is false and while the app is not in front. When the person asked for less motion it stands still. | `PrestoCVNext/DesignSystem/BeatingHeart.swift` |
| `Motion` | An enum with one case for each animation of the app. | `PrestoCVNext/DesignSystem/Motion.swift` |
| `motion(_:value:)` | `animation(_:value:)` with the animation of the case. When the person asked for less motion, the change shows at once. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `Motion.fan` | `.spring(duration: 0.7, bounce: 0.3)`. The covers of the welcome, which open like a fan once, with a small overshoot. | `PrestoCVNext/DesignSystem/FirstRunHeader.swift` |
| `Motion.notice` | `.easeInOut(duration: 0.3)`. A notice that leaves the top of a page once the person hides it. | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `Motion.quick` | `.easeInOut(duration: 0.2)`. A small change of state in place, such as a preview that dims while it is made again. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `Motion.statusChange` | `.easeInOut(duration: 0.25)`. The save status that turns into the next one under the open CV's name: the words and the mark cross-fade. | `PrestoCVNext/DesignSystem/SaveStatusTitle.swift` |
| `pageShadow()` | `shadow(color: .black.opacity(0.15), radius: 12, y: 8)`. The shadow of a page that lies on the screen, such as the preview of the PDF. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `pasteButtonDress()` | `labelStyle(.titleAndIcon)`, `tint(.pasteButton)`, `buttonBorderShape(.action)`, `controlSize(.extraLarge)` and a smallest height of `TapTarget.minimumHeight`. The dress of the system's paste button, which takes no button style: its tint is its fill, under white words. The control itself stays in `Platform`: only the system's own button reads the clipboard without a question. | `PrestoCVNext/Platform/PasteImportButton.swift` |
| `prominentBarButton()` | `buttonStyle(.glassProminent)` and `tint(.filledControl)`. The look of the one main action of a screen when it stands in a bar, and of the large button at the bottom of a sheet. | `PrestoCVNext/Features/Import/ImportView.swift` |
| `slidesFromTheTop()` | `transition(.move(edge: .top).combined(with: .opacity))`. A view that comes and goes through the top edge, under `Motion.notice`. | `PrestoCVNext/Features/Editor/EditorNotices.swift` |

## Components

A component owns one repeated pattern and its accessibility. The words and the accessibility identifier stay with the
screen that uses it.

| Component | What it is for | What it guarantees for accessibility | First user |
|---|---|---|---|
| `ActionButton` | The one button with a bezel, in the content of a screen or a notice, in the look of its emphasis. Its wide form is as wide as its column. | It is never under the smallest tap target and it grows with the text. The label of a filled button is white on a fill on which white reads. | `PrestoCVNext/Features/Shell/LegacyImportReportView.swift` |
| `ActionRow` | A row that acts when the person taps it: it copies, shares, clears, buys, or opens a sheet. The caller gives the words, or the words with a symbol role, and the action. Its form with a sign (`RowSign`) is a row of a form or a list as wide as its words, such as the row that adds an entry, and the row that removes one, in the middle of its row. Its form `inFormRow` is a row of a form of the system's height, with a coloured symbol tile in front of its words, such as the one that chooses a PDF. | It takes the width it is given, it is at least a tap target tall, and a tap anywhere on it counts. The forms with a sign and `inFormRow` set no height: the system's row gives it its height, at least a tap target, and takes the tap anywhere on the row. The row that removes takes the system's role that removes. | `PrestoCVNext/Features/Settings/SupportView.swift` |
| `AnswerRow` | What the person answered to a question, over the question, and the `MiniButton` that asks it again; under them a `FieldNote` for each thing the answer leaves to check. | VoiceOver reads the words and the notes as one element, then the button with its question, so that the buttons of a card of answers do not read alike. At the accessibility text sizes the button goes under the words. | `PrestoCVNext/Features/Editor/ReadyLinesPageView.swift` |
| `AppCard` | The app at the head of its settings: its icon, its name and its version. The caller gives the words. The icon is the image set `AppCardIcon`, a picture of `PrestoCV.icon` (see "Make the picture of the app's icon again"). | VoiceOver reads the texts as one element and skips the icon. At the accessibility text sizes the icon stands over the texts. The person can select the version. | `PrestoCVNext/Features/Settings/SettingsView.swift` |
| `BeatingHeart` | The heart that opens the tip page: a large pink tile that beats while no purchase runs (`heartbeat(while:)`), and bounces once when a tip is given (`bounce(on:)`). | VoiceOver skips it. With Reduce Motion it stands still. | `PrestoCVNext/Features/Settings/TipJarView.swift` |
| `BottomButton` | The large button at the bottom of a sheet, for its one main action: words with a symbol role, as wide as the sheet, in the look of `prominentBarButton()`. A screen pins it under its scroll with `safeAreaInset(edge: .bottom)`. | It is at least a tap target tall and grows with the text. Its white label reads on its fill in every appearance. The caller sets what VoiceOver reads of its state. | `PrestoCVNext/Features/Export/ExportSheetView.swift` |
| `ButtonEmphasis` | How a button stands among the others of its notice or screen. | — | `PrestoCVNext/Features/Editor/ActionEmphasisLook.swift` |
| `ButtonEmphasis.destructive` | A way that drops what the person made: bordered, in red. | It is never filled. | `PrestoCVNext/Features/Shell/LegacyImportReportView.swift` |
| `ButtonEmphasis.preferred` | The way to take, the one that keeps the person's work: filled. One per notice or screen at most. | — | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `ButtonEmphasis.standard` | Another way, which drops nothing: bordered. | — | `PrestoCVNext/Features/Import/ImportingOverlay.swift` |
| `CaptionedText` | A text of a `ProposalCard` under its small caption: the person's own in grey, or the proposed one with its changed words bold, underlined and on `accentWash`, and Edit at the far side of the caption. | VoiceOver reads the caption, then what changed, then the text. | `PrestoCVNext/Features/Editor/CorrectionsPageView.swift` |
| `changingBarTitle(_:)` | The title of a sheet whose title changes while it shows, such as the chat's, beside `sheetTitleBar`. | VoiceOver can go on reading the title before when the bar draws its own; this one reads as it shows. | `PrestoCVNext/Features/Coach/CoachChatView.swift` |
| `ChatBubble` | One message of a chat: the question at the leading side on the ground of a card, what the person answered at the trailing side on the wash of the accent, or in grey, with no ground, that the question was passed over. A tap on what the person answered or passed over opens the question again. An answer left in another language than the CV's says so under its bubble, in amber (`waitingInk`). | VoiceOver reads the words in the order of the chat. What takes a tap reads as a button, with a hint that says what the tap does, and is a full tap target. It is as wide as its column at the accessibility text sizes, and no word breaks inside. The line under an answer is part of its button, for the tap and for VoiceOver. | `PrestoCVNext/Features/Coach/CoachChatView.swift` |
| `ChatFootnote` | A line about a whole chat, such as what becomes of the answers, in grey. The screen puts one in the bar and one among the messages, and only the one that fits the text size shows. | At the accessibility text sizes it scrolls with the messages, so that it takes no room from the question. No word breaks inside. | `PrestoCVNext/Features/Coach/CoachChatView.swift` |
| `ChatFootnote.Place` | Where one of the two stands. | — | `PrestoCVNext/DesignSystem/ChatFootnote.swift` |
| `ChatFootnote.Place.bar` | In the bar where the person writes, at the regular text sizes. | — | `PrestoCVNext/Features/Coach/CoachChatView.swift` |
| `ChatFootnote.Place.messages` | Among the messages, at the accessibility text sizes. | — | `PrestoCVNext/Features/Coach/CoachChatView.swift` |
| `ChatInputBar` | The bar under a chat where the person writes an answer: a field on glass and the round button that sends it. | VoiceOver reads the question as the name of the field, and the note about an answer that was not taken with it. A tap beside the text puts the cursor in it. The field grows with its text up to a few lines. | `PrestoCVNext/Features/Coach/CoachChatView.swift` |
| `ChatSendButton` | The round button that sends an answer, an arrow on the filled accent; grey while there is nothing to send. | A full tap target on each side. It reads what it does, stops growing at the largest regular text size and shows the large content viewer. | `PrestoCVNext/DesignSystem/ChatInputBar.swift` |
| `ChatSending` | What that button does: its words, whether there is something to send, its identifier and its action. | The words are what VoiceOver reads. | `PrestoCVNext/Features/Coach/CoachChatView.swift` |
| `Chip` | A small capsule among others of its kind that opens what it names, such as a skill in the editor: the person's text on one line, cut at its end (at the accessibility text sizes it wraps), with the level of a skill after it in grey; or a plus and the words that add one. The caller gives the words, the action and, for a chip that has one, the menu a long press opens; chips stand side by side in a `FlowLayout`. | Its capsule is a little shorter than a tap target, and its tap target is a tap target tall and at least as wide: the whole chip and the room above and under it take the tap. It grows with the text. VoiceOver reads the text as its name and the level as its value; the chip that adds reads the words the caller gives, which say what it adds. | `PrestoCVNext/Features/Editor/ChipsSection.swift` |
| `ChipContent` | What a chip shows. | — | `PrestoCVNext/DesignSystem/Chip.swift` |
| `ChipContent.add` | A plus and short words that add an item, with the words VoiceOver reads, which say what it adds. | — | `PrestoCVNext/Features/Editor/ChipsSection.swift` |
| `ChipContent.item` | The person's text, and the level of a skill after it in grey, with the words VoiceOver reads of the level. | — | `PrestoCVNext/Features/Editor/ChipsSection.swift` |
| `ChipMenuItem` | One entry of the menu a long press on a chip opens: its words, its symbol, its role and its action. | — | `PrestoCVNext/DesignSystem/Chip.swift` |
| `ChoiceRow` | One way to start among others: a tile with its symbol, its title over a line that says what it does, and a chevron. The caller gives the words, the symbol role, a case of `TileColour` and the action. It may give the size of the tile too: the title is strong with `TileSize.prominent`. | It is an `ActionRow`: at least a tap target tall, and a tap anywhere on it counts. Its texts read as text, never in the tint, and VoiceOver reads it as one button, title first. The tile keeps its symbol at every text size. At the accessibility text sizes the tile stands above the words, which take the whole width, and the chevron goes. No word breaks inside. | `PrestoCVNext/Features/FirstRun/StartChoicesView.swift` |
| `CopyPill` | The small button beside a text the person may take whole: a symbol and a word on a grey capsule, which says so once the text is copied. | Its tap area is at least a tap target tall, and the capsule grows with the text. It takes its own tap, so a tap on the text beside it copies nothing. | `PrestoCVNext/Features/Import/ImportReviewSheet.swift` |
| `CopyRow` | An example phrase that a tap copies: the phrase in full, and under it a small line in the accent, with a symbol, that says what the tap does and then where to paste the phrase. The caller makes the copy, words it and says it. | The whole row takes the tap. VoiceOver reads the phrase as one button, with what the tap does as its hint and where to paste it as its value once copied; Voice Control also takes the word of the small line. The row keeps its height when its small line changes, at the sizes where both fit one line. At the accessibility text sizes the symbol goes away. | `PrestoCVNext/Features/Editor/PhraseExampleRows.swift` |
| `CVPageThumbnail` | A small picture of a CV's page: the top of its design drawn as bars and lines in the colours of its palette, so that a CV can be told from another at a glance. A sketch drawn in SwiftUI, never a render of the PDF, so a long list draws at once and keeps nothing. Before the look is known it is a grey outline with grey lines. | VoiceOver skips it: the words beside it say the CV's name and its design. | `PrestoCVNext/DesignSystem/ListRow.swift` |
| `DecidedRow` | What the person decided on a text: the decision, the place, the text on one line, or whole where the page is about it alone, and the button that takes it back or opens it again. A green tick stands before a decision just made. | VoiceOver reads the words as one element, the text whole, then the button. At the accessibility text sizes the text shows whole and the pieces stand one under the other. | `PrestoCVNext/Features/Editor/CorrectionsPageView.swift` |
| `DisclosureRow` | A row that opens and closes what is under it, such as the file a support mail carries. The caller gives the words, the identifier and the content. | It is at least a tap target tall. VoiceOver reads whether it is open, as for any disclosure group of the system. | `PrestoCVNext/Features/Settings/SupportView.swift` |
| `EmptyStateView` | A screen or a column that has nothing to show yet: a symbol, a title, a message that says what to do, and the actions it offers. | It scrolls, so it stays usable at the largest text size. Its symbol grows with the text, and VoiceOver skips the symbol. | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `ErrorStateView` | A screen for something that went wrong: a title, then a notice card with the tile of a problem, the message and the code that names the failure, then the one filled action that tries again. | VoiceOver focus moves to the title when it appears, and reads the tone's word before the message. It scrolls at the largest text size. | `PrestoCVNext/App/CompositionFailedView.swift` |
| `FieldFocus` | The two focuses a field of a form answers to, by one name: the keyboard's and VoiceOver's. | A form can move VoiceOver to a field by its name. | `PrestoCVNext/Features/Editor/CertificationsSection.swift` |
| `FieldLabel` | The label above a field. | It is for the eye only: the field carries the label for VoiceOver. A tap on it goes through to the field. | `PrestoCVNext/DesignSystem/ParagraphField.swift` |
| `FieldNote` | A note under a field about the text in it: a warning symbol and what to do. | The field carries the note's words for VoiceOver, so they are read once. A symbol and words carry the meaning, never the colour alone. The note takes the height its lines need. | `PrestoCVNext/Features/Editor/DateFields.swift` |
| `FirstRunHeader` | The welcome of the first run on the brand's green, with three CV covers that open like a fan once, and the ways to start under it. The caller gives the welcome's words and the ways. | At the accessibility text sizes and in compact height the ways come first and the welcome follows without its covers, so that each way can be tapped without scrolling. The covers are hidden from VoiceOver, and with Reduce Motion they are open from the start. | `PrestoCVNext/Features/FirstRun/FirstRunView.swift` |
| `FlowLayout` | Pieces side by side, as many on a line as the width holds, then on the next line, such as the chips of the skills. A piece wider than the line takes the line's width. | At the accessibility text sizes each piece stands on a line of its own. In a language read from the right, the lines start at the right. | `PrestoCVNext/Features/Editor/ChipsSection.swift` |
| `FlowLines` | Where each piece of a `FlowLayout` stands, from the sizes of the pieces and the width of the lines: its arithmetic, which a test reads. | — | `PrestoCVNext/DesignSystem/FlowLayout.swift` |
| `focusingOnTap(_:as:reaching:)` | Puts the cursor in a labeled field on a tap anywhere in it that its text input does not take itself: the tap makes the text input the first responder (`TextInputReach`), since a field keeps no keyboard focus of its own. On a Mac, and where the field shows no text input, the tap moves the form's focus by the field's name. | The whole field, with its label, is the tap area. The tap area is hidden from VoiceOver. | `PrestoCVNext/DesignSystem/ParagraphField.swift` |
| `footerTextStyle()` | The look of a note under a list or a group of controls: small and secondary. | It follows the text size. It is not for the label of a button: a hierarchical style takes the button's tint there. | `PrestoCVNext/Features/Editor/SaveStatusLine.swift` |
| `Glyph` | A large symbol that opens a screen or stands where content will be. | It grows with the person's text size, and VoiceOver skips it: the words beside it say what it shows. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `Glyph.Size` | How large a glyph is at the default text size. | — | `PrestoCVNext/DesignSystem/Glyph.swift` |
| `Glyph.Size.openingTile` | The symbol in the large tile that opens a page (`IconSize.openingTile`). | — | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `Glyph.Size.state` | A state screen: empty, failed, not ready yet (`IconSize.state`). | — | `PrestoCVNext/DesignSystem/EmptyStateView.swift` |
| `InlineNotice` | A message that stands among the content it is about, drawn as a card: a tile in the colour of its tone at its head, the message, the actions it offers, and the button that hides it when it can be hidden. A notice that leads somewhere has a row under a line for it (`NoticeLead`). | VoiceOver reads the tone's word in place of the tile, then the message and each button as elements of their own, inside one container, and the button that hides it last. At the accessibility text sizes the tile and that button stand above the message, so that the words take the whole width. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `InspectorPanel` | The column beside a page on a wide screen: what the caller gives stands on the grey of a grouped list, one block under the other, and scrolls on its own. | It fades in as the page makes room, and shows at once when the person asked for less motion. VoiceOver reads it after the page. | `PrestoCVNext/DesignSystem/InspectorPanel.swift` |
| `inspectorPanel(isShown:roomChanged:panel:)` | Shows an `InspectorPanel` at the trailing side of the page while it is shown (`InspectorColumn.width`), and says whether the page has room for it (`InspectorColumn.fits`). | The page keeps its place, and its focus, when the column comes and goes. It goes around a split view, never around a stack, whose bar would end at the column. It is not the system's inspector, which took the Done button from the keyboard in a narrow window. | `PrestoCVNext/Features/Export/LivePreviewColumn.swift` |
| `KeyboardDoneBar` | The bar with the button that puts the keyboard away. | The button is at least a tap target tall. | `PrestoCVNext/Features/Import/ImportView.swift` |
| `LabeledField` | A field for a line of text under its label, with the note about its text under it. Its row-value form is a short value at the trailing side of a row whose name says what it is, such as the year of a date: no label above, the text in grey, as wide as its text or its grey prompt. Its boxed form stands in a grey box inside a row that says something else, such as the value a phrase waits for: the label takes the whole width, and what the caller gives, such as the button that takes the value, stands beside the box. | VoiceOver reads the label as the field's name, and the note with the field. The field is at least a tap target tall. At the accessibility text sizes the line wraps, so the whole text can be read. The row-value form keeps its label for VoiceOver, is at least a tap target wide, and a tap on it puts the cursor in it. | `PrestoCVNext/Features/Editor/DateFields.swift` |
| `LinkRow` | A row that leaves the app: its words and an arrow, where a row that stays in the app has a chevron. | The whole row takes the tap, it is at least a tap target tall, and VoiceOver skips the arrow and reads the hint. | `PrestoCVNext/Features/Settings/SettingsView.swift` |
| `ListRow` | A row of a list whose selection takes the tap: a title over a line of detail, then a note in small print and the line of a status, each when the screen gives one. The screen gives the words; the actions, the menu, the swipes and the accessibility identifier stay with it. | It takes the width it is given and it is at least a tap target tall. VoiceOver reads it as one element, the title first. A detail that is empty takes no line. The note is in the language the screen shows. | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `ListRowLeading` | The piece in front of the texts of a `ListRow`. A case lands with its first user. | — | `PrestoCVNext/DesignSystem/ListRow.swift` |
| `ListRowLeading.page` | The page of a CV, at the size the row shows it: small beside the texts, large above them and centred. At the accessibility text sizes it stands above the texts. | VoiceOver skips the page. | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `ListRowLeading.tile` | The symbol of what the row stands for on a tile of a colour that tells the rows of a list apart: beside the texts, and above them at the accessibility text sizes. The screen names the symbol role and the case of `TileColour`. | VoiceOver skips the tile: the words of the row say what it stands for. | `PrestoCVNext/Features/Settings/DiagnosticsView.swift` |
| `LoadingView` | A screen that waits: a progress indicator and what it waits for. | The indicator and the text are one element for VoiceOver, and VoiceOver focus moves to it when it appears. | `PrestoCVNext/App/RootView.swift` |
| `LookCard` | One choice of the look of the PDF: its sample, its name under it, and a ring with a tick when it is chosen. A colour shows no name. The caller gives the name, a case of `LookCardSample`, whether it is chosen, and the action. | The whole card takes the tap and it is at least a tap target tall. VoiceOver reads its name with the selected trait when it is chosen, and skips the sample. At the accessibility text sizes it is a row: the sample beside the name, and the tick at the end. | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `LookCardGrid` | All the look cards of one part of the look, in a grid that fills the width of its column, such as the page of all the designs. | At the accessibility text sizes the cards stand one under the other, and the page scrolls them. | `PrestoCVNext/Features/Export/AllDesignsView.swift` |
| `LookCardSample` | What a look card shows above its name. Its samples are content of the CV, drawn as the PDF prints it. | — | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `LookCardSample.colours` | A palette: a circle of its colours, one colour or two side by side; empty for a palette the app cannot draw. | — | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `LookCardSample.letters` | A font scheme: the letters "Aa" in its face, at a size that follows the text size. | — | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `LookCardSample.page` | A design: its page in the shape of A4, from its picture, on `paper`; a plain page when it has none. | — | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `LookCardSample.symbol` | A choice drawn as a symbol role at the size of the letters, such as the design's own fonts. | — | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `LookCardStrip` | The look cards of one part of the look, in a row that scrolls sideways, opens on the chosen card and brings it in sight again when cards join before it. | At the accessibility text sizes the cards stand one under the other, and the page scrolls them. | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `MiniButton` | A small button inside a row or a card: its words on a capsule, filled for the way to take and grey for another. Its filling form shares the width of a `ProposalCard`, is as tall as a tap target and can be filled with the accent too. Off, it is grey and so are its words. | Its tap target is a full one, taller than the capsule. It grows with the text, and takes its own tap in a row of a list. | `PrestoCVNext/Features/Editor/ReadyLinesPageView.swift` |
| `MoreRow` | The last row of a list that shows a few of its rows first: it shows the others. Its words say how many, and an arrow down stands at the far side. | The whole row takes the tap and is at least a tap target tall. VoiceOver skips the arrow. | `PrestoCVNext/Features/Editor/PhraseExampleRows.swift` |
| `NameAndValue` | A name and, at the far side of the line, its value. | At the accessibility text sizes the value goes under the name, so a long one is never cut. | `PrestoCVNext/DesignSystem/PriceCapsule.swift` |
| `NameCard` | The card of a person's CV: a small page of the CV, the name large, the job title, a line for each way to reach the person with its symbol, and a chevron. The caller gives plain strings, the placeholder of a blank name, the symbol roles of the lines, the look of the page (nil until it is known), the label VoiceOver reads and the action. It takes the width it is given. | It is an `ActionRow`: at least a tap target tall, and a tap anywhere on it counts. Its texts read as text, never in the tint, and VoiceOver reads it as one button with the caller's label. At the accessibility text sizes the page stands above the words. | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `NoticeAction` | One action a notice or an empty state offers: its title, what VoiceOver reads for it, the name UI tests find it by, and its emphasis. | Voice Control takes the title on screen first, then the label VoiceOver reads. | `PrestoCVNext/Features/CVList/KeptNoticeView.swift` |
| `NoticeButtons` | The buttons of a notice or an empty state, in the order given, each in the look of its emphasis. | They stand side by side when they fit, and one under the other when they do not. | `PrestoCVNext/DesignSystem/EmptyStateView.swift` |
| `NoticeDismissButton` | The button that hides a notice card: an X alone on a small round backing, at the card's top trailing corner, level with its tile. | Its tap target is a full tap target on each side. VoiceOver reads the action's label or its title, and Voice Control takes both. The X stops growing at the largest of the regular text sizes, and offers the system's large content viewer instead. | `PrestoCVNext/DesignSystem/InlineNotice.swift` |
| `NoticeLead` | Where a notice leads: the action of the row under it, and how many things wait there. | — | `PrestoCVNext/Features/Import/ImportReviewNotice.swift` |
| `NoticeLeadRow` | The row of a notice that goes on: its words, the count in grey and a chevron, as wide as the card. | It is a `PageRow`, so at least a tap target tall. VoiceOver reads the label of the action, then the count. | `PrestoCVNext/DesignSystem/InlineNotice.swift` |
| `NumberedStep` | One step of a guide whose steps are done in order: its number, a quiet mark in a column of its own, and its words beside it. The caller gives the number and the words, which leave the number out. | VoiceOver reads the step as one text, its number first. At the accessibility text sizes the number stands over the words, which keep the whole width. | `PrestoCVNext/Features/Import/LinkedInGuide.swift` |
| `OfferRow` | A row in a section of its own that offers something to take or leave: a symbol tile, a title over a line, an arrow, and the X that puts the offer away. | The row and the X take their own taps, each on a full tap target, and VoiceOver reads them apart. At the accessibility text sizes the tile stands over the words. | `PrestoCVNext/Features/Editor/ReadyLinesCardSection.swift` |
| `OverlayIconButton` | A button that is a symbol alone, laid over content, on a small round backing. | Its tap target is a full tap target on each side. The caller gives the key of the words VoiceOver reads. The button stops growing at the largest of the regular text sizes, and offers the system's large content viewer instead. | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `PageLinkButton` | Words with a chevron after them, in the tint and as wide as the words, that open a page of the app from beside what the page is about, such as See all beside the title of the designs. The caller gives the words, the name of the page and the action. | It is at least a tap target tall and wide, and the whole of it takes the tap. VoiceOver reads the name of the page; Voice Control takes the words on screen too. | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `PageLinkRow` | A fixed row that opens a page of the app: its words, and the chevron the system draws. Its form with two lines shows a `ListRow` as its words: a title over a line of detail, given as written, with a leading piece in front, such as a notice among the licences. | The system's row: the system's list gives it its height, as it does for any link, and VoiceOver reads it as a button, the title first. | `PrestoCVNext/Features/Settings/SettingsView.swift` |
| `PageLook` | What a page is drawn with: the sketch of its design and the colours of its palette. | — | `PrestoCVNext/Features/CVList/CVRowForm.swift` |
| `PageOpening` | The opening of a page that asks for something: a mark, a title and a line of detail, centred on the page's own ground. It is a row of the page's list, so it scrolls away with it. The caller gives the three pieces. | VoiceOver reads the title as a heading. | `PrestoCVNext/Features/Settings/TipJarView.swift` |
| `PagePalette` | The ink and the page of a CV's own palette: content of the CV, not a role of the app. Its initialiser from red, green and blue is in `PrestoCVNext/DesignSystem/Colours.swift`. | — | `PrestoCVNext/Features/CVList/CVRowForm.swift` |
| `PagePlaceholder` | The page that stands in the place of a preview while there is no PDF: an empty page with the symbol of a preview, at the size of the preview. The caller gives where it stands. | VoiceOver skips it: the lines around it say where the export stands. | `PrestoCVNext/Features/Export/ExportedPage.swift` |
| `PagePreview` | The preview of a PDF: its first page, small, in the shape of A4, as a page that lies on the screen. A tap on it opens the whole PDF; while the PDF is made again the page stays dimmed under a spinner (`Opacity.replaced`, `Motion.quick`). Its corner button is `OverlayIconButton`. The caller gives where it stands (`PagePreviewPlace`), the page, the words of the corner button and its identifier. | VoiceOver skips the page and reaches the whole PDF through the corner button, which shows once the page is laid out. The page takes no touch, so a drag on it moves the screen. | `PrestoCVNext/Features/Export/ExportedPage.swift` |
| `PagePreviewPlace` | Where the preview of a PDF stands, which sets how large its page is. | — | `PrestoCVNext/DesignSystem/PagePreview.swift` |
| `PagePreviewPlace.aboveTheRest` | Above what goes with it, in the one column of a narrow screen: a small page, a share of the height (`PreviewHeight.share`). | — | `PrestoCVNext/Features/Export/ExportSheetView.swift` |
| `PagePreviewPlace.column` | In a column of its own beside the rest, on a wide screen, or in an `InspectorPanel`: the page as large as the column lets it be. | — | `PrestoCVNext/Features/Export/ExportSheetView.swift` |
| `PageRow` | The row of a form that opens a page of its own: a title, a line under it, a level and a chevron. | The texts are the person's own, so they read as text and never in the tint. The level goes under the texts at the accessibility text sizes. The row is at least a tap target tall. | `PrestoCVNext/Features/Editor/EntryRow.swift` |
| `PageSketch` | How a design lays out the top of its page, drawn small. A case lands with its design. | — | `PrestoCVNext/Features/CVList/CVRowForm.swift` |
| `PageSketch.compact` | The name and its line, with no rule under them. | — | `PrestoCVNext/Features/CVList/CVRowForm.swift` |
| `PageSketch.minimal` | The name centred, a thin grey rule under it. | — | `PrestoCVNext/Features/CVList/CVRowForm.swift` |
| `PageSketch.modern` | A band of the ink across the top, with the name in it in the colour of the page. | — | `PrestoCVNext/Features/CVList/CVRowForm.swift` |
| `PageSketch.plain` | Lines of text with no heading of their own: a design the app does not draw. | — | `PrestoCVNext/Features/CVList/CVRowForm.swift` |
| `PageSketch.professional` | The name at the leading side in the ink, a grey line under it, then a rule in the ink. | — | `PrestoCVNext/Features/CVList/CVRowForm.swift` |
| `PageThumbnailSize` | How large a page is drawn; its height follows the shape of an A4 page. | — | `PrestoCVNext/DesignSystem/ListRow.swift` |
| `PageThumbnailSize.card` | In the card of the CV saved last. | — | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `PageThumbnailSize.large` | The page of the one CV, in the middle of the screen. | — | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `PageThumbnailSize.small` | Beside the words of a row. | — | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `ParagraphField` | A field of several lines under its label. Its return key starts a new line, and it shows its whole text: the form scrolls, not the field. Its boxed form stands in a grey box inside a card. | VoiceOver reads the label as the field's name. The field is a few lines tall before the person writes, and taller at a larger text size. | `PrestoCVNext/Features/Editor/SummarySection.swift` |
| `PriceCapsule` | The price at the end of a row that buys, in the accent on a grey capsule. It is no button of its own. | The row around it takes the tap. It grows with the text. | `PrestoCVNext/DesignSystem/PriceCapsule.swift` |
| `PricedWords` | The label of an `ActionRow` that buys: a symbol tile, what is bought, and its price in a `PriceCapsule`, or a spinner while the purchase runs. | VoiceOver reads the name with the price, as the row's label. At the accessibility text sizes the price goes under the name. | `PrestoCVNext/Features/Settings/TipJarView.swift` |
| `ProgressLine` | How far the person is in a series of steps, as a thin line under the bar. | It is hidden from VoiceOver: the title of the screen says the same in words. | `PrestoCVNext/Features/Coach/CoachChatView.swift` |
| `ProposalCard` | A card that proposes a change of a text of the person's: its place, or a caution mark with a title, the texts, why the last action changed nothing, and the ways on: all grey when they weigh the same, or one filled when it is the way to take. | Its head is a heading, where the screen can move VoiceOver. The buttons share the line while each title fits on one line there, and stand one under the other when one does not. | `PrestoCVNext/Features/Editor/CorrectionsPageView.swift` |
| `ProposalCardAction` | One way on of a `ProposalCard`, off while it cannot be taken. | — | `PrestoCVNext/Features/Editor/CorrectionsPageView.swift` |
| `ProposalCardHead` | What a `ProposalCard` is about, at its head. | — | `PrestoCVNext/Features/Editor/CorrectionsPageView.swift` |
| `ProposalCardHead.caption` | The small caption of the one text the card proposes, and Edit, if the text can be changed, at the far side. | VoiceOver reads the caption as the heading, then Edit, then the text. | `PrestoCVNext/Features/Editor/ProposedProfilePageView.swift` |
| `ProposalCardHead.field` | Nothing above the open field of the card's text: the field's label says what it is. | — | `PrestoCVNext/Features/Editor/ProposedProfilePageView.swift` |
| `ProposalCardHead.place` | The place of the text. | — | `PrestoCVNext/Features/Editor/CorrectionsPageView.swift` |
| `ProposalCardHead.toCheck` | Something for the person to look at, after the caution mark, then the place. | — | `PrestoCVNext/Features/Editor/CorrectionsPageView.swift` |
| `ProposalPart` | A piece of a phrase the person can take. | — | `PrestoCVNext/Features/Editor/ReadyLineWords.swift` |
| `ProposalPart.gap` | The word that stands in a gap, on an amber ground with round corners. | The word says what is missing, not only the colour. | `PrestoCVNext/Features/Editor/ReadyLineWords.swift` |
| `ProposalPart.words` | Words as they are. | — | `PrestoCVNext/Features/Editor/ReadyLineWords.swift` |
| `ProposalRow` | A phrase the person can take: a `StateMarkRow` with the phrase and its notes under it, each on lines of its own, and below them what the phrase needs, such as the field of its gap. | VoiceOver reads the phrase and where it stands as one element, as the caller words them; what is below keeps its own. The screen moves VoiceOver to the phrase by its name, such as when the button below goes away. | `PrestoCVNext/Features/Editor/ReadyLinesPageView.swift` |
| `ProposalText` | The phrase of a `ProposalRow`, which breaks into lines as a sentence does, its gaps too. A screen does not write it. | It grows with the text. | `PrestoCVNext/DesignSystem/ProposalRow.swift` |
| `QuickPick` | A short answer given with a tap, under the question of a chat or in a row of a form; among several that can be chosen together, a chosen one has a tick, the wash and a ring. It can start with the flag of a country, as the languages of the CV do. | Its tap target is a full one. It reads as a button, and as selected when it is chosen. Its words wrap and never break inside. The flag is for the eye only, and is not drawn at the accessibility text sizes. | `PrestoCVNext/Features/Coach/CoachChatView.swift` |
| `QuickPickGround` | What a `QuickPick` stands on, which decides the ground of its capsule. | — | `PrestoCVNext/DesignSystem/QuickPick.swift` |
| `QuickPickGround.page` | The grey of a chat: the ground of a card. | — | `PrestoCVNext/DesignSystem/QuickPick.swift` |
| `QuickPickGround.row` | A row or a card: the grey of a chip. | — | `PrestoCVNext/Features/Editor/ReadyLinesPageView.swift` |
| `QuietCapsuleArrangement` | One way the two buttons of a `QuietCapsulePair` can stand, and which ways are tried at a text size: a rule that a test reads. | — | `PrestoCVNext/DesignSystem/QuietCapsulePair.swift` |
| `QuietCapsuleButton` | A quiet button of the approved designs: a symbol and words on a grey capsule, as wide as its column, such as Export PDF on the card of the latest CV. It takes its own tap, so in a row of a list it never selects the row. | It is at least a tap target tall and grows with the text. Its words are read whole: the symbol goes at the accessibility text sizes, and wherever the longest word has no room beside it; a word with no room even so is made smaller. Over the default text size, words on several lines keep `Spacing.small` above and under them. VoiceOver reads the label the caller gives, which names what the button acts on; Voice Control takes the words on screen too. | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `QuietCapsulePair` | Two quiet buttons on a card: side by side, as wide as each other, while both titles fit on one line beside their symbols, and one under the other, as wide as the card, as soon as one does not. Both show their symbol, or both leave it out. | Up to the default text size the two always stand side by side, each with the room for its own words. At the accessibility text sizes they always stand one under the other, without the symbols. | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `QuietCapsuleWords` | What a `QuietCapsuleButton` shows: what it has room for by itself, or what its pair chose for both. A screen does not set it. | — | `PrestoCVNext/DesignSystem/QuietCapsulePair.swift` |
| `QuietCapsuleWords.asTheyFit` | The symbol and the words where each word has room beside it, else the words alone. | — | `PrestoCVNext/DesignSystem/QuietCapsulePair.swift` |
| `QuietCapsuleWords.symbolAndOneLine` | The symbol, and the words on one line. | — | `PrestoCVNext/DesignSystem/QuietCapsulePair.swift` |
| `QuietCapsuleWords.symbolAndWords` | The symbol, and the words on as many lines as they need. | — | `PrestoCVNext/DesignSystem/QuietCapsulePair.swift` |
| `QuietCapsuleWords.wordsAlone` | The words alone. | — | `PrestoCVNext/DesignSystem/QuietCapsulePair.swift` |
| `ReadableMargins` | The leading and trailing margins that keep the rows of a scrolling form at the readable width. | — | `PrestoCVNext/DesignSystem/ReadableWidthModifier.swift` |
| `readableScrollContent()` | Keeps the rows of a scrolling list or form at the readable width, centred, while its background fills the space. | Where the space is narrower, the rows keep the system's margins. | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `readableWidth()` | Limits a view to the readable width and centres it in the space it is given. | — | `PrestoCVNext/Features/Editor/EditorNotices.swift` |
| `ReviewRow` | A value to check, as a row that leads to its field: a mark, where the value stands, the person's own text, why to check it, and a chevron. | It is an `ActionRow`, so at least a tap target tall, and a tap anywhere on it counts. VoiceOver reads the place, the value and the reason as one button. | `PrestoCVNext/Features/Import/ImportReviewSheet.swift` |
| `roomAroundLines()` | `Spacing.small` above and under a text on several lines in a capsule; nothing around a text on one line. A screen does not use it. | Only over the default text size. | `PrestoCVNext/DesignSystem/QuietCapsuleButton.swift` |
| `roomySheetDetents(isNarrow:)` | `sheetDetents()` on a narrow screen; on a wide one the sheet opens as a roomy page at once. | At the accessibility text sizes the sheet opens at full height. | `PrestoCVNext/Features/Import/ImportReviewSheet.swift` |
| `RowSign` | The sign in front of the words of an `ActionRow` as wide as its words: its symbol and its colour, the role of the row, and where its words stand. | The words say what the sign says. The row that removes takes the system's role that removes. | `PrestoCVNext/DesignSystem/ActionRow.swift` |
| `RowSign.add` | The row adds an entry to a section: a plus in a circle, in `addMark`. | — | `PrestoCVNext/Features/Editor/RowsSection.swift` |
| `RowSign.remove` | The row removes an entry: the words (`borderedRemovalLabel`) and the bin (`removalMark`) in one red, in the middle of the row. | — | `PrestoCVNext/Features/Editor/EntryPage.swift` |
| `RowText` | A sentence in a row of its own where a control would be, such as "The log is empty." on the support page. | It is as tall as the row it stands for, so the form keeps its rhythm. | `PrestoCVNext/Features/Settings/SupportView.swift` |
| `SampleColour` | A colour of a palette, as its red, green and blue from 0 to 1: content of the CV, drawn as the PDF prints it. | — | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `SampleTypeface` | The face of a font scheme's sample. | — | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `SampleTypeface.avenir` | Avenir Next, which every system the app runs on holds. | — | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `SampleTypeface.rounded` | A rounded face. | — | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `SampleTypeface.serif` | A face with serifs. | — | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `SampleTypeface.system` | The system's face. | — | `PrestoCVNext/Features/Export/LookPicker.swift` |
| `SaveStatusInForm` | The save status as the first section of a form, only where the bar cannot hold it: at the accessibility text sizes, and while the status explains a problem. The caller gives the line. | It shows the words in full, in one place at a time with `SaveStatusTitle`. | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `SaveStatusTitle` | The title of the bar over a page stored as the person types: the name, small, on one line, and under it the save status after a mark. A screen puts it in its bar with `saveStatusTitle(_:status:isBrief:mark:statusIdentifier:voiceOver:)`. | VoiceOver reads the name, then the status, and the words say what the mark says. It grows with the text up to the size of the system's bar titles and offers the large content viewer; at the accessibility text sizes it shows the name alone. A change of status cross-fades, at once under Reduce Motion. | `PrestoCVNext/Features/Editor/SaveStatusLook.swift` |
| `saveStatusTitle(_:status:isBrief:mark:statusIdentifier:voiceOver:)` | Puts `SaveStatusTitle` in the principal place of the page's bar. The caller gives the name, the status's words, whether they are brief, the mark, the identifier of the words and, when the page moves VoiceOver to the name, its focus. | It reads the page's text size outside the bar, as `SaveStatusInForm` does, so the status shows in one place at a time. | `PrestoCVNext/Features/Editor/EditorView.swift` |
| `SaveStatusTitle.Mark` | The mark in front of the status's words. | — | `PrestoCVNext/Features/Editor/SaveStatusLook.swift` |
| `SaveStatusTitle.Mark.saved` | Work the store holds: a tick in `savedMark`. | — | `PrestoCVNext/Features/Editor/SaveStatusLook.swift` |
| `SaveStatusTitle.Mark.saving` | A save under way: turning arrows in the secondary colour. | — | `PrestoCVNext/Features/Editor/SaveStatusLook.swift` |
| `screenColumn(_:)` | Insets the column of a screen from the edges and keeps it at the readable width, centred. | — | `PrestoCVNext/DesignSystem/EmptyStateView.swift` |
| `ScreenInset` | How far the column of a screen stands from the edges. | — | `PrestoCVNext/DesignSystem/ReadableWidthModifier.swift` |
| `ScreenInset.content` | The content of a page or a sheet that scrolls, and a bar under it (`Spacing.medium`). | — | `PrestoCVNext/Features/Export/ExportSheetView.swift` |
| `ScreenInset.standalone` | A screen that stands alone: an empty or failed state, the welcome, the ways to start (`Spacing.large`). | — | `PrestoCVNext/DesignSystem/EmptyStateView.swift` |
| `ScreenTitle` | The headline of a screen. | VoiceOver announces it as a heading. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `SearchPill` | The field that searches a list, over it: a magnifier, one line of text on a grey capsule, and an X that empties it while it holds something. The caller gives the prompt, the words of the X and the focus. | It is at least a tap target tall, and a tap beside its text puts the cursor in it. VoiceOver reads the prompt as its name. The X is a full tap target and leaves the cursor in the field. At the accessibility text sizes the magnifier goes. | `PrestoCVNext/Features/Coach/TradeSearchView.swift` |
| `SectionHeader` | The title of a section of a list: in the lead's type, in the secondary colour. The caller gives the words. | VoiceOver announces it as a heading. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `selectionWash(_:)` | The look of the selected row of a list beside its page: the ground `accentWash` in place of the system's full fill, and every line in the colour of text. The caller says whether the row is selected, and names the modifier only on rows that stand on the ground of a column, not on cards. | The words of the row reach 4.5:1 on the wash. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `SheetBarButton` | What the one button of a sheet's bar does. It decides the place of the button and whether it shows a symbol. | — | `PrestoCVNext/DesignSystem/SheetBar.swift` |
| `SheetBarButton.cancel` | The sheet leaves and drops what was begun: words, at the place of a cancel. | — | `PrestoCVNext/Features/FirstRun/ExamplesSheet.swift` |
| `SheetBarButton.closeMark` | The sheet closes and nothing was begun in it: an X at the place of a cancel, whose words VoiceOver reads. | VoiceOver reads the words, and Voice Control takes them. | `PrestoCVNext/Features/Shell/NewCVSheet.swift` |
| `SheetBarButton.done` | The work of the sheet is done: words with the symbol that confirms, at the place of a confirmation. | — | `PrestoCVNext/Features/Import/ImportReviewSheet.swift` |
| `sheetDetents()` | The heights of a sheet that opens at half the screen and may grow to all of it. | At the accessibility text sizes the sheet opens at full height. | `PrestoCVNext/Features/Shell/NewCVSheet.swift` |
| `sheetTitleBar(_:button:words:actionIdentifier:action:)` | The bar of a sheet: the title, small, and its one button. A case of `SheetBarButton` says what the button does: it leaves, it is done, or it closes. | The button stands at the place the system gives to a cancel or to a confirmation. | `PrestoCVNext/Features/FirstRun/ExamplesSheet.swift` |
| `SideBySide` | Pieces side by side. The two buttons of a card stand in a `QuietCapsulePair` instead. | At the accessibility text sizes the pieces stand one under the other, at the leading edge. | `PrestoCVNext/Features/Editor/DateFields.swift` |
| `SideBySidePieces` | What stands side by side. It decides how the pieces line up and how far apart they are. | — | `PrestoCVNext/DesignSystem/SideBySide.swift` |
| `SideBySidePieces.fieldAndButton` | The box of a field, whose label stands over both, and the button that takes what it holds: level at the bottom, `Spacing.small` apart. | — | `PrestoCVNext/DesignSystem/LabeledField.swift` |
| `SideBySidePieces.markAndWords` | The mark in front of something the person can take, and its words: level at the first line, `Spacing.medium` apart. | — | `PrestoCVNext/DesignSystem/StateMarkRow.swift` |
| `SideBySidePieces.numberAndWords` | The number of a step and its words: level at the first line, `Spacing.medium` apart. | — | `PrestoCVNext/DesignSystem/NumberedStep.swift` |
| `SideBySidePieces.rowParts` | The parts of one row, such as its texts and its level: centred on each other, `Spacing.small` apart. | — | `PrestoCVNext/Features/Export/HeadingsLanguageLine.swift` |
| `SideBySidePieces.textAndButton` | A text of several lines and the button that acts on it: level at the top, `Spacing.small` apart. | — | `PrestoCVNext/Features/Import/ImportReviewSheet.swift` |
| `SideBySidePieces.tileAndWords` | A tile, or the app's icon, and the words beside it: centred on each other, `Spacing.medium` apart. | — | `PrestoCVNext/DesignSystem/TiledWords.swift` |
| `SignedWords` | The label of an `ActionRow` with a sign. A screen does not write it. | — | `PrestoCVNext/DesignSystem/ActionRow.swift` |
| `StateMark` | Where a thing the person can take stands. The shape says it as the colour does. | — | `PrestoCVNext/Features/Editor/ReadyLineWords.swift` |
| `StateMark.open` | It is offered, and not taken: an empty circle in the secondary colour. | — | `PrestoCVNext/Features/Editor/ReadyLineWords.swift` |
| `StateMark.taken` | It is taken: a filled tick in `savedMark`. | — | `PrestoCVNext/Features/Editor/ReadyLineWords.swift` |
| `StateMark.waiting` | It is chosen, and waits for something of the person's: a dashed circle in `statusCaution`. | — | `PrestoCVNext/Features/Editor/ReadyLineWords.swift` |
| `StateMarkCard` | A card that says of things chosen or proposed where they stand, with a row for each: its mark or tile, a title over a line, and the `MiniButton` that leads to it. | VoiceOver reads the words of a row as one element, then its button. At the accessibility text sizes the pieces stand one under the other. | `PrestoCVNext/Features/Export/ExportNotice.swift` |
| `StateMarkCardLead` | What stands before the words of a `StateMarkCardRow`. | — | `PrestoCVNext/Features/Export/ExportNotice.swift` |
| `StateMarkCardLead.mark` | Where a thing the person chose stands. | — | `PrestoCVNext/Features/Export/ExportNotice.swift` |
| `StateMarkCardLead.tile` | A symbol on a tile, for something the app proposes. | — | `PrestoCVNext/Features/Export/ExportNotice.swift` |
| `StateMarkCardRow` | One row of a `StateMarkCard`. | — | `PrestoCVNext/Features/Export/ExportNotice.swift` |
| `StateMarkImage` | The mark of a `StateMark`, in a column of its own. | VoiceOver skips it: the piece around it says the same in words. It grows with the text. | `PrestoCVNext/DesignSystem/StateMarkRow.swift` |
| `StateMarkRow` | A row the person ticks to take a thing and taps again to give it back: its mark, then the words. | The whole row takes the tap. At the accessibility text sizes the mark stands over the words. | `PrestoCVNext/DesignSystem/ProposalRow.swift` |
| `StatusLine` | One line that says where a thing stands: a mark in the colour of its tone, then the words in small print. | VoiceOver reads it as one element, and its words say what its colour says. It is not for the label of a button. | `PrestoCVNext/Features/Export/ShareFailedLine.swift` |
| `SwitchRow` | A switch with its label. The label is words. Its form `inFormRow` stands in a row of a form, as tall as the rows beside it. | It is at least a tap target tall; in a form row the system's row gives it that height. | `PrestoCVNext/Features/Editor/DateFields.swift` |
| `Symbol` | What a symbol says in the app. Its cases are the rows of the part "Symbols". | `Image(symbol:)` hides nothing from VoiceOver. The control that shows a symbol carries the words, and a view that shows one only as decoration hides it. | `PrestoCVNext/Features/Export/MissingFieldsView.swift` |
| `SymbolTile` | A symbol in white on a small square of colour with round corners, such as the one at the head of a notice card. The caller gives the symbol role, a case of `TileColour` and a case of `TileSize`. | VoiceOver skips it: the view that shows it gives the words its colour stands for when no word on screen says them. It grows with the text up to the largest of the regular text sizes. | `PrestoCVNext/DesignSystem/InlineNotice.swift` |
| `TextBox` | A box for a long text, such as a CV to import, with words in it while it is empty. Its height grows with the text size up to a share of the screen, and a long text scrolls inside it. | VoiceOver reads the label as the field's name; the words in the empty box are for the eye only. | `PrestoCVNext/Features/Import/ImportView.swift` |
| `textBoxRoom()` | Tells the text boxes of a page the height of its screen without the keyboard. | A box does not shrink while the person types. | `PrestoCVNext/Features/Import/ImportView.swift` |
| `TextWithRoomForItsWords` | A text of the app that asks for the width of its widest word and no more, so that a `ViewThatFits` takes it wherever none of its words would break. | At the size the person chose. | `PrestoCVNext/DesignSystem/QuietCapsuleButton.swift` |
| `TickRow` | A row that picks one thing among several, with a tick at the far side when it is the chosen one. | The whole row takes the tap. VoiceOver reads it as one element, and the chosen row has the selected trait. | `PrestoCVNext/Features/Settings/DiagnosticsView.swift` |
| `TileColour` | The colour under the symbol of a tile: a colour role on which the white symbol reaches 3:1 in every appearance. | — | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `TileColour.accent` | The app's accent on a row, such as the coach's: `filledControl`. | — | `PrestoCVNext/Features/FirstRun/StartChoicesView.swift` |
| `TileColour.amber` | A dark amber on the row of the large tip: `amberTile`. | — | `PrestoCVNext/Features/Settings/TipJarView.swift` |
| `TileColour.azure` | A deep azure on a row: `azureTile`. | — | `PrestoCVNext/Features/FirstRun/StartChoicesView.swift` |
| `TileColour.cyan` | A deep cyan on the header of the profiles: `cyanTile`. | — | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `TileColour.green` | A deep green on the header of the languages: `greenTile`. | — | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `TileColour.grey` | A grey on a row, for a way that brings nothing of its own: `greyTile`. | — | `PrestoCVNext/Features/FirstRun/StartChoicesView.swift` |
| `TileColour.ink` | Near black on the row of the source code: `inkTile`. | — | `PrestoCVNext/Features/Settings/SettingsView.swift` |
| `TileColour.iris` | A deep blue violet on the header of the summary, and on the import among the ways to start: `irisTile`. | — | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `TileColour.mint` | A deep mint on the header of the certifications: `mintTile`. | — | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `TileColour.orange` | The orange of the warning tile on a row: `warningTile`. | — | `PrestoCVNext/Features/FirstRun/StartChoicesView.swift` |
| `TileColour.pink` | A deep pink on the header of the interests: `pinkTile`. | — | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `TileColour.problem` | Something went wrong: `problemTile`. | — | `PrestoCVNext/DesignSystem/Tone.swift` |
| `TileColour.violet` | A deep violet on the header of the skills and on the row of LinkedIn's archive: `violetTile`. | — | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `TileColour.warning` | It works, and a part is missing: `warningTile`. | — | `PrestoCVNext/DesignSystem/Tone.swift` |
| `TiledSectionHeader` | The header of a section of a form: a small tile with the section's symbol on its colour, the title in the heading type, and the count of the section's entries at the far side, when the caller gives one. The caller gives the words, the symbol role, a case of `TileColour` and the count with its spoken words. | VoiceOver reads it as one heading: the title, then the count in words. The tile stops growing at the largest of the regular text sizes. At the accessibility text sizes the tile and the count stand above the title, which takes the whole width and breaks only between words. | `PrestoCVNext/Features/Editor/SectionLook.swift` |
| `TiledWords` | The words of a row after a coloured symbol tile, such as the privacy policy in the settings. `PageLinkRow`, `LinkRow`, `PricedWords` and `ActionRow` in a form draw it; a screen does not write it. | VoiceOver skips the tile. At the accessibility text sizes the tile stands over the words, which keep the whole width. | `PrestoCVNext/DesignSystem/PageLinkRow.swift` |
| `TileSize` | How large a tile is at the default text size. | — | `PrestoCVNext/DesignSystem/SymbolTile.swift` |
| `TileSize.header` | In front of the title of a section, with a smaller symbol (`TileSide.header`). | — | `PrestoCVNext/DesignSystem/TiledSectionHeader.swift` |
| `TileSize.notice` | At the head of a notice card, level with the first line of its words (`TileSide.notice`). | — | `PrestoCVNext/DesignSystem/InlineNotice.swift` |
| `TileSize.opening` | At the head of a page, over its title (`TileSide.opening`). | — | `PrestoCVNext/DesignSystem/BeatingHeart.swift` |
| `TileSize.prominent` | At the head of the one row that leads the others, such as the coach's among the ways to start (`TileSide.prominent`). | — | `PrestoCVNext/Features/FirstRun/StartChoicesView.swift` |
| `TileSize.row` | At the head of a row, such as a way to start a CV (`TileSide.row`). | — | `PrestoCVNext/DesignSystem/ChoiceRow.swift` |
| `TintedButton` | A button of a few words in the tint, with no ground, inside a card, such as Edit or Undo. | At least a tap target tall. Its symbol goes at the accessibility text sizes. VoiceOver reads the label of its action. | `PrestoCVNext/DesignSystem/DecidedRow.swift` |
| `Tone` | What a status line or a notice says about the thing it stands by. A tone gives the mark its symbol and its colour, and a notice its tile and the word VoiceOver reads for it. | The words say the same as the mark, so the colour is never the only sign. | `PrestoCVNext/DesignSystem/StatusLine.swift` |
| `Tone.caution` | It works, and a part is missing. | — | `PrestoCVNext/Features/CVList/CVRowView.swift` |
| `Tone.done` | A piece of work went through. | — | `PrestoCVNext/Features/Export/ShareOutcomeLine.swift` |
| `Tone.information` | A fact to know, with nothing wrong: an azure tile. | — | `PrestoCVNext/Features/Editor/NoticeToneLook.swift` |
| `Tone.problem` | Something went wrong and the person can act on it. | — | `PrestoCVNext/Features/Export/ShareFailedLine.swift` |
| `underTheWordsOfAMark()` | Sets what stands under the words of a `StateMarkRow` in line with them. | At the accessibility text sizes it stands at the leading edge, as the words do. | `PrestoCVNext/DesignSystem/ProposalRow.swift` |
| `ValueMenu` | A picker shown as a menu, or held in one, that carries its chosen value. The caller gives the name, the choices and a case of `ValueMenuForm`. | It is at least a tap target tall. VoiceOver reads the name, also when the name is hidden. The value alone stays on one line. | `PrestoCVNext/Features/Editor/DateFields.swift` |
| `ValueMenuForm` | How a value menu shows its name and its value. | — | `PrestoCVNext/DesignSystem/ValueMenu.swift` |
| `ValueMenuForm.nameShown` | The name at the leading side, the value at the far side. | — | `PrestoCVNext/Features/Editor/LevelPicker.swift` |
| `ValueMenuForm.quietValue` | The name at the leading side, and the value at the far side in the secondary colour, for a value that is the person's own text. A value too long for the line goes under the name, at the name's leading edge, and wraps. The arrows stand at the far side of the row either way. | VoiceOver reads the name and the value; Voice Control takes the name alone. A tap anywhere on its row of a form opens it, the margins included; where a field shares the row (`sharesItsRow`), the field keeps its taps. | `PrestoCVNext/Features/Editor/ProficiencyPicker.swift` |
| `ValueMenuForm.valueAlone` | The value alone, in the secondary colour, on one line as wide as its words, beside other parts of a row that carries the name, such as the month of a date. At the accessibility text sizes it breaks between its words. | — | `PrestoCVNext/Features/Editor/DateFields.swift` |
| `WholeWordsText` | A text, such as a title, a label or the code of an error, that breaks between its words and never inside one. | At the accessibility text sizes it takes the largest size at which each of its words fits on a line. It is never smaller than the largest of the regular sizes, unless the piece that holds it names a smaller one, as `QuietCapsuleButton` does. | `PrestoCVNext/Features/CVList/CVListView.swift` |
| `WideButtonWords` | The label of the wide form of `ActionButton`: a title that takes the width it is given. A screen does not write it. | — | `PrestoCVNext/DesignSystem/ActionButton.swift` |
| `WordFit` | The sizes and the words that `WholeWordsText` tries. | — | `PrestoCVNext/DesignSystem/WholeWordsText.swift` |
| `wordsLanguage(_:app:)` | The language of the words of a part of the app that is not in the app's own, such as the coach's chat with its questions in the CV's language. The pieces inside look their words up in it. | VoiceOver reads the words with the voice of that language. A piece that makes a `Text` for such a part makes it with `spokenIn:`. | `PrestoCVNext/Features/Coach/CoachChatView.swift` |

### Pieces whose height no Mac test measures

A piece of the folder that sets a height of its own (`TapTarget.minimumHeight`) is measured on the Mac:
`TappableRowTests` or `ActionButtonTests` names each view its file declares (`LedgerTests`, on Linux). A bullet below
names each file that no Mac test measures yet, with the reason, and no other: the pull request that measures it also
removes its bullet.

- `ChatInputBar.swift`: the field where the person writes an answer in a chat. No Mac test measures its height: the
  helper `laidOutSize(of:at:width:)` does not lay a text field out at its smallest height.
- `KeyboardDoneBar.swift`: the bar with the button that puts the keyboard away. No Mac test measures its button
  yet.
- `LabeledField.swift`: the field for a line of text under its label. No Mac test measures its height yet: the helper
  `laidOutSize(of:at:width:)`, an `ImageRenderer`, does not lay its text field out at its smallest height.
  `FieldLabel`, the label above the field, lets a tap go through to the field and sets no height of its own.
- `SearchPill.swift`: the field that searches a list. No Mac test measures its height: the helper
  `laidOutSize(of:at:width:)` does not lay a text field out at its smallest height.

## Use a component, never build one in a screen

In a page you write no system control: a row, a button, a switch, a menu and a field come from the folder. You write
`Button` only in a bar, a menu, a swipe action or a dialog.

A button with a bezel is `ActionButton`. A row is a row component. Anything else that takes a tap or an entry is a
component of `PrestoCVNext/DesignSystem`. A screen gives the words, the symbol role and the action; it never builds
the piece. `Tools/check-linux.sh` fails:

- a system control in a page (the family `systemControl`). A control stands in a page unless the system draws it: in a
  toolbar and its items, in a swipe action, in a context menu, in the content of a menu, in an alert, in a
  confirmation dialog, in the menu bar of the Mac, in the suggestions of a search field, or in the accessibility
  actions and the accessibility representation. A sheet, a popover, a cover, an inspector and the destination of a
  navigation open a page again, also from inside such a place: a bar item that opens a popover does not make the
  popover a bar. An overlay, a background, a safe-area inset and a safe-area bar are no place of their own: in a
  page they are a part of the page, and inside such a place they stay a part of that place. A private property or
  function of the file counts as such a place only when every use of its name stands in one. It must be a computed
  property or a function, used by its bare name (also after `self.` or `Self.`), and its name must be the only one
  of that name in the file. A private type counts in the same way. A screen declares no wrapper of a control, and
  nothing that has the name of such a place (`toolbar`, `alert`, `contextMenu` and the like);
- a tap target, a tap shape, a gesture or the button trait for VoiceOver in a screen (`tapTarget`);
- a read of the text size, a layout chosen by it, or a measure scaled by it (`textSize`);
- a label that is built from stacks, images, shapes, frames, paddings or other modifiers that dress or place a view
  (`label`). A label is one view: two views in one label are a row built in a screen. A label that is a name is
  read where the file declares it; a label that comes from a stored property, from a parameter or from another file
  cannot be read, and fails. So a screen declares no wrapper around a row or a button of the folder. This family
  reads the labels a screen still writes: the label of a button in a bar or in a menu, and a label handed to a
  component.

These checks are a wall against an honest mistake and a careless copy. They are not a wall against someone who hides
a control on purpose: that case belongs to the review, with the list "What a reviewer checks, because no check can"
below. So the checks stop here. A new pattern joins a check only when one word does it and no line of the app
matches it. Every other form joins that list, as one line, by name.

| I need … | Use … | Until the planned piece exists |
|---|---|---|
| a row that does something when it is tapped: copy, share, clear, buy, open a sheet, pick a file | `ActionRow`, with words or with words and a symbol role; for a row of a form with a symbol tile, its form with a case of `TileColour` | |
| the same row, and it removes something | `ActionRow` with the role that removes; for a row of a form that removes an entry, as wide as its words, `ActionRow` with a sign (`RowSign.remove`) | |
| a row of a form that adds an entry, as wide as its words | `ActionRow` with a sign (`RowSign.add`) | |
| a row that opens a page of the app | `PageRow` for a row of the person's own text, and for one that stands under it in the editor, such as the proposed profile; `PageLinkRow` for a fixed row with words, and its form with two lines and a leading piece for a title over a line of detail given as written | |
| a step of a guide whose steps are done in order | `NumberedStep` | |
| a row that leaves the app | `LinkRow`, with a symbol role and a case of `TileColour` for one with a tile | |
| a row that shows a name and its value, and acts | `ActionRow` with `NameAndValue` as its label; for a price, with `PricedWords` | |
| a row that picks one thing among several | `TickRow` | |
| a switch | `SwitchRow`, and its form for a row of a form | |
| a menu that carries its chosen value | `ValueMenu` with a case of `ValueMenuForm` | |
| a row that opens and closes what is under it | `DisclosureRow` | |
| a sentence in a row where a control would be | `RowText` | |
| the app's icon, name and version at the head of the settings | `AppCard` | |
| the opening of a page: a mark, a title, a line | `PageOpening` | |
| a row of a list whose selection takes the tap: a title over a line of detail | `ListRow` | |
| a list row with the page of a CV in front | `ListRow` with a case of `ListRowLeading` | |
| a list row with a tile in front and something at its far side | `ListRow` with `ListRowLeading.tile`, inside the row that takes the tap (`TickRow`, the two-line form of `PageLinkRow`) | |
| a value to check that leads to its field | `ReviewRow` | |
| one way to start among others: a tile, a title over a line, a chevron | `ChoiceRow` with a case of `TileColour`; for the one way that leads the others, with `TileSize.prominent` | |
| the welcome of the first run, with the ways to start under it | `FirstRunHeader` | |
| a button with a bezel | `ActionButton` with its emphasis; its wide form for one as wide as its column | |
| the main action of a bar | a `Button` with words, and `prominentBarButton()` | |
| a button in a bar, a menu, an alert, a question or a swipe action | a `Button` with words, or with words and a symbol role: the system draws it | |
| a symbol alone as a button over content | `OverlayIconButton` | |
| the large button at the bottom of a sheet | `BottomButton` | |
| a choice of the look of the PDF, with its sample | `LookCard` in a `LookCardStrip`; all the choices of a part, on a page of their own, in a `LookCardGrid` | |
| the small first page of a PDF that opens the whole PDF | `PagePreview`, and `PagePlaceholder` while there is no PDF | |
| a column beside a page on a wide screen | `inspectorPanel(isShown:roomChanged:panel:)` | |
| words that open a page beside what the page is about, such as See all | `PageLinkButton` | |
| a quiet button of the approved designs | `QuietCapsuleButton`; two on a card, in a `QuietCapsulePair` | |
| a small button inside a row or a card | `MiniButton` | |
| a small button of the approved designs that starts the next step | | planned: `ProminentCapsuleButton` (#706) |
| a skill the person ticks to put it in the CV, or a phrase to complete, with the field of its gap | `ProposalRow`; for another thing to take, `StateMarkRow` with a case of `StateMark` | |
| the row that shows the rest of a list | `MoreRow` | |
| an offer the person can put away | `OfferRow` | |
| a card that says what waits, and leads to it | `StateMarkCard` | |
| an answer the person gave and can change | `AnswerRow` | |
| a text of the person's with a change to accept or refuse, and what they decided | `ProposalCard`, `DecidedRow` | |
| a small button with no ground inside a card, such as Edit or Undo | `TintedButton` | |
| a small button that copies the text beside it | `CopyPill` | |
| an example phrase that a tap copies | `CopyRow` | |
| a search over the rows of a list | `SearchPill`, in the bar at the top of the list, which the screen lays over it | |
| a chat of questions and answers | `ChatBubble` for each message, `QuickPick` in a `FlowLayout` for an answer given with a tap, `ChatInputBar`, with its `ChatSendButton`, for one that is written, `ProgressLine` for how far it is, `ChatFootnote` for a line about the whole chat | |
| the bar of a sheet | `sheetTitleBar` with a case of `SheetBarButton`: it leaves, it is done, it closes with words, or it closes with an X (`closeMark`) | |
| the heights of a sheet | `sheetDetents()`; for a sheet that is a roomy page on a wide screen, `roomySheetDetents(isNarrow:)` | |
| two pieces side by side, one under the other at the largest text sizes | `SideBySide` with a case of `SideBySidePieces`; for a name and its value, `NameAndValue` | |
| a field with its label, a field of several lines, a box for a long text | `LabeledField`, `ParagraphField`, `TextBox` | |
| Done above the keyboard | `KeyboardDoneBar` | |
| a notice with its actions | `InlineNotice` with `NoticeAction`, a `Tone`, and the action of the button that hides it (`NoticeDismissButton`); a row that goes on from it, `NoticeLead` | |
| a line that says how something went | `StatusLine` | |
| a screen that is empty, failed or loading | `EmptyStateView`, `ErrorStateView`, `LoadingView` | |
| the title and the footer of a section | the system's `Section` with words, or with `SectionHeader` in a list of the approved designs; `footerTextStyle()` for a footer outside a form | |
| a card, a chip | `card()`; `Chip` with a case of `ChipContent`, side by side in a `FlowLayout` | |

### A new screen

A new screen, and a new part of a screen, is written with the roles and the components from its first pull request,
in the look the maintainer approved. That look is the visual pass (#693): each of its tickets names the mock-ups of its
screens. A screen is never written first in the look of before, to be moved later. A screen that no approved mock-up
shows gets its design approved in its issue before its code. When it needs a piece that the ledger gives to another
ticket, it waits for that ticket, or takes the piece over: its pull request builds the piece in the folder, and the
row of the ledger names its issue as the owner.

### When no component fits

A screen that needs a row, a button or another piece that takes a tap, and finds none in the table, adds it to
`PrestoCVNext/DesignSystem` in the same pull request: a new component, or a new case or form of one that exists. That
screen is its first user. The pull request adds its row to the table of components and its line to the table above.
The piece is never built in the screen first, not even for one use.

A new case is better than a new component when the piece is the same thing with one more choice: a role, a symbol, an
emphasis, a kind of pieces. One form with a named case is better than several forms with one user each: the bar of a
sheet has one form and three kinds of button. A parameter never carries a look value: no colour, no font, no number.
Fixed words come in as a key or a string resource, and the component builds the `Text`.

### What a reviewer checks, because no check can

- A row that takes no tap and is built from stacks in a screen. The checks read controls, tap targets and labels; a
  row of plain text is none of them. If the same layout stands in a second screen, it moves to the folder.
- A second copy of such a row, or of any layout: two screens that write the same stack with the same gaps.
- A row under a list with a selection, where the list takes the tap and the screen writes no control: such a row is
  `ListRow`.
- An open slot of the folder (a view that takes any content, such as `SideBySide` or `NameAndValue`), used outside a
  label to build a row in a screen.
- A view from another file or from a parameter that stands inside a choice or a group of a label
  (`if busy { ProgressView() } else { content }`). The check follows a name through its own file, and it refuses a
  label that is such a name alone; inside a choice or a group it does not see where the view comes from.
- A control built with UIKit or AppKit in `Platform`, and a gesture recogniser of UIKit. The checks read the names of
  the system's SwiftUI controls and gestures.
- A section that opens and closes (`Section(isExpanded:)`): no name of the checks' list holds it.
- A link inside a `Text` (markdown, or an attributed string).
- A `Table`.
- A `TabView`.
- A search field. Its suggestions are a place where the system draws; the field itself is on no list.
- A member that a screen reaches through a key path: the check does not count it as a use.
- The destination of a `NavigationLink` that is written in a bar, a menu, a swipe action or a dialog: it is a page,
  and the check reads it as a part of that place.
- A control inside an `if` whose condition runs over two lines and ends with a place that takes a lone closure
  (`|| route == .toolbar {`, and so `contextMenu` and `swipeActions`). The check reads the statement on the line of
  the place word only, so it takes the block of the `if` for that place and lets the control pass.
- `labelsHidden()` on a component.
- A tint on a component.
- A fixed height on a row component.
- A drag with the button trait: a view that a screen makes draggable (`onDrag`, `draggable`) and that acts as a
  button.
- A `Text` that a component takes where a key would do. Two parameters are a `Text` on purpose: the title of
  `sheetTitleBar` and the level of `PageRow`. A new parameter for fixed words is a key or a string resource.
- A modifier that no family reads: `rotation3DEffect`, `hoverEffect`, `scrollContentBackground`,
  `presentationCornerRadius`, `cornerRadius` with a token, `listSectionSpacing`, `menuIndicator`.
- A look that is chosen by a size that is not the text size: a comparison of a control size or of a size class.
- A card that is built as a `ViewModifier` in a screen, and a type whose conformance to a style, a shape or a layout
  is written on the line after its name.
- A form of a component that has lost its last user, while another form still uses the name.
- A new component that is an old one under a second name.
- A second view that holds a control, in a file of the folder whose first view has its line in the table of this
  chapter. `LedgerTests` checks files, not components: it does not see the second view. Give it its own line.
- A file of the folder held by a name that is not its view: any name the file declares counts as its line in the
  table of this chapter, a modifier included (`SheetBar.swift` is held by `sheetTitleBar`).
- A piece that takes a tap only through a modifier of the folder (`.sheetTitleBar(…)`) is not in the set of pieces
  that take a tap.
- A piece that `TappableRowTests` or `ActionButtonTests` names and does not lay out: `LedgerTests` reads the name, not
  the measurement.
- A class whose superclass takes `ButtonStyle` as a generic argument (`class X: Base<any ButtonStyle>`):
  `ButtonPressTests` reads it as a button style.
- A code block under a bullet of "Pieces whose height no Mac test measures": `LedgerTests` reads its words as the
  bullet's reason.
- A number that the number family does not read: in `Platform`, a number on a line of its own inside a look call that
  is split over lines, and a constant that is used in a look call on another line; in the folder, a measure written in
  `Motion.swift` or `Typography.swift`, and a second statement on a `static let` line.
- A fixed height on a view that holds text: it stops the text from growing as a line limit does.
- The header of a section that a screen builds from stacks, and a modifier of `View` that a screen declares to dress a
  view.
- A planned piece of the ledger that a screen builds under another name, and a member of another type that has the
  name of a modifier or of a case of the folder (the first-user check reads it as a user).
- A colour put on a ground that has no pair in `docs/design/contrast-pairs.json`: `ContrastPairsTests` asks one
  pair for each role, not one for each ground, so `statusProblem` put on a card passes.
- A role that takes a colour of the system: `ContrastPairsTests` matches the pair to the role by the name the pair
  gives, and nothing shows that the pair's colour is the one the role draws.
- A key written twice inside one entry of `docs/design/look-exceptions.json` or `docs/design/look-pending.json`: the
  checks read those files with `JSONDecoder`, which keeps one of the two values and says nothing.
- A new permanent entry: is its reason a behaviour, and could a component give it instead?

## Ledger

The ledger lists the shared pieces that the planned tickets need and that the folder does not hold yet. Each piece has
one owner: the ticket that builds it, in its first pull request, with a screen of that ticket as its first user.
Another ticket that needs the piece waits for it, or takes it over and becomes its owner (see "A new screen"). A
planned name is the name the piece will have: the pull request that builds the piece uses it, or changes the row.

When a piece is built, its pull request turns the row to `landed` with its file, or removes the row, and adds the row
of the piece to the table of its kind. A piece built in a screen under a planned name fails `LedgerTests`.

| Piece | Kind | Owner | Status | File | What it replaces |
|---|---|---|---|---|---|
| `accentWash` | colour role | #694 | landed | `PrestoCVNext/DesignSystem/Colours.swift` | Nothing today: the system's full fill on the selected CV. Needed also by #711. |
| `AddChip` | a case of `Chip` | #710 | planned | — | Nothing today. |
| `AnswerRow` | component | #720 | landed | `PrestoCVNext/DesignSystem/AnswerRow.swift` | Nothing today. |
| `AppCard` | component | #701 | landed | `PrestoCVNext/DesignSystem/AppCard.swift` | Two rows that showed the version and the build at the end of the settings (`NamedValueRow`, gone with them). |
| `ApplicationHeader` | component | #707 | planned | — | Nothing today. |
| `ApplicationRow` | component | #706 | planned | — | The row of an application with its status line. Needed also by #707, #709, #711. |
| `ArtEmptyState` | component | #709 | planned | — | Nothing today. |
| `BeatingHeart` | component | #701 | landed | `PrestoCVNext/DesignSystem/BeatingHeart.swift` | Nothing today. |
| `borderedLabel` | colour role | #730 | landed | `PrestoCVNext/DesignSystem/Colours.swift` | The accent label of a bordered `ActionButton`, and the price of a tip on its capsule. |
| `borderedRemovalLabel` | colour role | #730 | landed | `PrestoCVNext/DesignSystem/Colours.swift` | The red label of a bordered `ActionButton` that removes, and the red words of a row that removes. |
| `BottomButton` | component | #699 | landed | `PrestoCVNext/DesignSystem/BottomButton.swift` | The large button at the bottom of a sheet. Needed also by #707, #717. |
| `brand` | colour role | #695 | landed | `PrestoCVNext/DesignSystem/Colours.swift` | Nothing today. The welcome of the first run is its first user. |
| `CalendarLeaf` | component | #706 | planned | — | Nothing today. |
| `CaptionedText` | component | #993 | landed | `PrestoCVNext/DesignSystem/ProposalCard.swift` | Nothing today. |
| `card()` | modifier | #702 | landed | `PrestoCVNext/DesignSystem/Card.swift` | The frame of a notice, which was a plain block. The notice is its first user. Needed also by #694, #695, #699, #700, #701. |
| `ChatBubble` | component | #719 | landed | `PrestoCVNext/DesignSystem/ChatBubble.swift` | Nothing today. |
| `ChatFootnote` | component | #719 | landed | `PrestoCVNext/DesignSystem/ChatFootnote.swift` | Nothing today. |
| `ChatInputBar` | component | #719 | landed | `PrestoCVNext/DesignSystem/ChatInputBar.swift` | Nothing today. |
| `ChecklistRow` | component | #713 | planned | — | Nothing today. |
| `Chip` | component | #697 | landed | `PrestoCVNext/DesignSystem/Chip.swift` | The rows of the skills and of the interests in the editor, a text field each, and a skill's level menu on its row (`PrestoCVNext/Features/Editor/SkillsSection.swift`, `PrestoCVNext/Features/Editor/InterestsSection.swift`). Its later cases belong to #710 and #720. |
| `ChoiceRow` | component | #695 | landed | `PrestoCVNext/DesignSystem/ChoiceRow.swift` | The private `ChoiceButton` of the ways to start (`PrestoCVNext/Features/FirstRun/StartChoicesView.swift`). Needed also by #718. |
| `closeMark` | a case of `SheetBarButton` | #695 | landed | `PrestoCVNext/DesignSystem/SheetBar.swift` | A close button drawn as an X, at the leading side of a sheet's bar. #695 adds the case in `PrestoCVNext/DesignSystem/SheetBar.swift`, with the sheet of a new CV as its first user, and writes no bar in a screen. Needed also by #699, #701. |
| `CopyPill` | component | #700 | landed | `PrestoCVNext/DesignSystem/CopyPill.swift` | The row that copied in the import review, an `ActionRow` before. |
| `CopyRow` | component | #1070 | landed | `PrestoCVNext/DesignSystem/CopyRow.swift` | The `ProposalRow` of a phrase of the profile or of a duty, which put it in the CV. |
| `CountStrip` | component | #706 | planned | — | Nothing today. |
| `cutShortEdge()` | modifier | #919 | landed | `PrestoCVNext/DesignSystem/CutShortEdge.swift` | The flat cut of the editor's notices where the form is short of room. |
| `CVPageThumbnail` | component | #694 | landed | `PrestoCVNext/DesignSystem/CVPageThumbnail.swift` | Nothing today. Needed also by #696, #700, #706. It lands in the main pull request of #694. |
| `DecidedRow` | component | #993 | landed | `PrestoCVNext/DesignSystem/DecidedRow.swift` | Nothing today. |
| `DocumentRow` | component | #707 | planned | — | Nothing today. |
| `Eyebrow` | component | #706 | planned | — | Nothing today. |
| `FirstRunHeader` | component | #695 | landed | `PrestoCVNext/DesignSystem/FirstRunHeader.swift` | The welcome of the first run, with its motion (`Motion.fan`), and the hero symbol it showed. |
| `FlowLayout` | layout | #697 | landed | `PrestoCVNext/DesignSystem/FlowLayout.swift` | Nothing: the chips of the skills and of the interests are its first users. |
| `HapticCue` | role | #694 | landed | `PrestoCVNext/DesignSystem/HapticCue.swift` | The one haptic of before, written in a screen with the system's own success value (`PrestoCVNext/Features/Settings/TipJarView.swift`). #696 added `addition`, for a row of the editor. Needed also by #698, #699, #701. |
| `information` | a case of `Tone` | #702 | landed | `PrestoCVNext/DesignSystem/Tone.swift` | Nothing today. The notice of the diagnostics is its first user, with an azure tile, the symbol `information` and the word `notice.tone.info`. |
| `InspectorPanel` | component | #703 | landed | `PrestoCVNext/DesignSystem/InspectorPanel.swift` | The CV's page beside its form on an iPad held sideways (`LivePreviewColumn`). |
| `JourneySteps` | component | #706 | planned | — | Nothing today. |
| `LargeTile` | component | #718 | planned | — | Nothing today. |
| `LetterPage` | component | #717 | planned | — | Nothing today. |
| `LetterThumbnail` | component | #707 | planned | — | Nothing today. Needed also by #709, #710. It is not `LetterPage`. |
| `ListRow` | component | #694 | landed | `PrestoCVNext/DesignSystem/ListRow.swift` | The rows "a title over a line of detail" that screens build: the CV list, the examples, the licences, the diagnostics, the report of the old app's CVs, with their tap targets and their built labels. The row landed in the first pull request of #694, as the CV list reads today, with the CV list as its first user. Its form with a leading piece, one form with two named cases (a tile, a thumbnail of a page): the thumbnail landed in the main pull request of #694, and the tile in the main pull request of #702, which #694's plan pointed to, with the runs of the diagnostics and the licences (through `PageLinkRow`) as its first users; the report of the old app's CVs uses the row without a piece. Needed also by #695, #696, #700, #701. |
| `LookCard` | component | #699 | landed | `PrestoCVNext/DesignSystem/LookCard.swift` | `LookItemButton` and `LookSample` of the look picker. Needed also by #703. |
| `MiniButton` | component | #720 | landed | `PrestoCVNext/DesignSystem/MiniButton.swift` | Nothing today. Needed also by #715. |
| `NameCard` | component | #696 | landed | `PrestoCVNext/DesignSystem/NameCard.swift` | Nothing today: the editor showed the person's details as fields at the top of its form. Needed also by #700. |
| `NextStepCard` | component | #706 | planned | — | Nothing today. Needed also by #707. |
| `NoteRow` | component | #707 | planned | — | Nothing today. |
| `NumberedStep` | component | #749 | landed | `PrestoCVNext/DesignSystem/NumberedStep.swift` | The steps of LinkedIn's archive, plain texts with the number among the words. |
| `OptionRow` | component | #714 | planned | — | Nothing today. |
| `OutcomeCard` | component | #714 | planned | — | Nothing today. |
| `PagePreview` | component | #699 | landed | `PrestoCVNext/DesignSystem/PagePreview.swift` | The preview of the PDF in the export sheet and beside the editor, with the tap that opens it; its corner button is `OverlayIconButton`. |
| `paper` | colour role | #699 | landed | `PrestoCVNext/DesignSystem/Colours.swift` | The white of a page sample in the look picker. The grey ground behind the pages of the PDF (`PrestoCVNext/Platform/PDFPagesView.swift`) is a ground, not paper: it takes `plainCardGround`. |
| `PriceCapsule` | component | #701 | landed | `PrestoCVNext/DesignSystem/PriceCapsule.swift` | The grey price at the end of the row of a tip. #701 also moved the row that opens and closes on the support page, and the tall text under it, into the folder: `DisclosureRow` and `RowText`. |
| `ProgressLine` | component | #719 | landed | `PrestoCVNext/DesignSystem/ProgressLine.swift` | Nothing today. |
| `ProminentCapsuleButton` | component | #706 | planned | — | Nothing today. Needed also by #707, #710. |
| `ProposalCard` | component | #993 | landed | `PrestoCVNext/DesignSystem/ProposalCard.swift` | Nothing today. |
| `ProposalRow` | component | #720 | landed | `PrestoCVNext/DesignSystem/ProposalRow.swift` | Nothing today. |
| `QuickPick` | component | #719 | landed | `PrestoCVNext/DesignSystem/QuickPick.swift` | Nothing today. |
| `QuietCapsuleButton` | component | #694 | landed | `PrestoCVNext/DesignSystem/QuietCapsuleButton.swift` | Nothing today. Needed also by #699, #700. |
| `ReviewRow` | component | #700 | landed | `PrestoCVNext/DesignSystem/ReviewRow.swift` | The rows of the import review, which led nowhere before. |
| `rowDress(_:)` | modifier | #694 | planned | — | Nothing today. It lets one section show its rows as cards (see "How to change the look"). It lands with its first real user. |
| `SaveStatusTitle` | component | #696 | landed | `PrestoCVNext/DesignSystem/SaveStatusTitle.swift` | `SaveStatusLine` at the top of the editor's form. Needed also by #698. |
| `SearchPill` | component | #718 | landed | `PrestoCVNext/DesignSystem/SearchPill.swift` | Nothing today. The search of the person's trade is its first user. Needed also by #706, #711. |
| `SectionHeader` | component | #694 | landed | `PrestoCVNext/DesignSystem/SectionHeader.swift` | Section titles written with a font role in a screen. It lands in the main pull request of #694, with the header of the other CVs as its first user. Needed also by #695, #696. |
| `SegmentedControl` | component | #716 | planned | — | Nothing today. |
| `StageColour` | the colours of `StageTile` | #706 | planned | — | Nothing today. |
| `StageTile` | component | #706 | planned | — | Nothing today. |
| `StageTracker` | component | #707 | planned | — | Nothing today. |
| `StateMarkRow` | component | #720 | landed | `PrestoCVNext/DesignSystem/StateMarkRow.swift` | Nothing today. Needed also by #715. |
| `swipeFill` | colour role | #704 | landed | `PrestoCVNext/DesignSystem/Colours.swift` | The accent as the fill of a swipe action in the CV list (`PrestoCVNext/Features/CVList/CVRowView.swift`), and the colour set `SwipeActionColor`. |
| `SymbolTile` | component | #702 | landed | `PrestoCVNext/DesignSystem/SymbolTile.swift` | Nothing today. The notice is its first user. A row shows a tile only when its screen names a tile colour; that form of a row lands with its first user, so no screen changes its look before its own ticket. #702 also owns the button that dismisses a notice card, `NoticeDismissButton`, landed with it. Needed also by #694, #695, #696, #699, #700, #701, #706. |
| `TagLabel` | component | #715 | planned | — | Nothing today. Needed also by #716. |
| `TileColour` | the colours of `SymbolTile` | #702 | landed | `PrestoCVNext/DesignSystem/SymbolTile.swift` | Nothing today. Its first cases are the problem's red and the warning's orange of a notice; a row's colours land with the row: #695 added `accent`, `azure`, `orange` and `grey` for the ways to start; #696 added `iris`, `violet`, `green`, `mint`, `pink` and `cyan` for the sections of the editor. |
| `TiledSectionHeader` | component | #696 | landed | `PrestoCVNext/DesignSystem/TiledSectionHeader.swift` | The plain titles of the editor's sections. Needed also by #697. |
| `TileSize` | the sizes of `SymbolTile` | #702 | landed | `PrestoCVNext/DesignSystem/SymbolTile.swift` | Nothing today. Its first case is the tile of a notice; #695 added `row`, the tile of a way to start; #696 added `header`, the small tile of a section's header; #718 added `prominent`, the larger tile of the row that leads the others. |
| `TintedButton` | component | #993 | landed | `PrestoCVNext/DesignSystem/TintedButton.swift` | Nothing today. |
| `TwoActionNotice` | component | #708 | planned | — | Nothing today. |
| `WashSelection` | modifier | #711 | planned | — | Nothing today. |

The test asks for one row for each new name. It cannot see one piece built under two names: a reviewer does.

A haptic is a case of `HapticCue`, played with `haptic(_:trigger:)`: the CV list plays one when a copy or a removal
went through, and the tip jar one when a tip did. The export sheet plays `success` when a save of the PDF went through.
The editor plays a light tap when a row is added and when a row goes, and none for a removal the person cancels.

Some pieces that later tickets need have no row, because each is a component or a case of one: the row that removes is
`ActionRow` with the role that removes, the row that leaves the app is `LinkRow`, and the button that shows content on
the whole screen is `OverlayIconButton`.

## What the checks hold, and how to read a failure

The checks are source checks. They read the text of the Swift files that git tracks, with comments and the text of
strings left out, so they run on Linux, where SwiftUI does not compile. `Tools/check-linux.sh origin/main` runs them
before every pull request. To run them alone:

```bash
swift test --package-path Tools/SourceChecks --filter LookValuesTests
```

The checks of the look live in `Tools/SourceChecks/Tests/SourceChecksTests/DesignSystem`.

| Check | What it holds |
|---|---|
| `LookValuesTests` | no look value outside its home file; a component takes roles and words, never a `Color`, a `Font`, a number or an `Animation`; no type outside the folder is a style, a shape or a layout; every type role follows the text size; the exception files, with the kind of every permanent entry; no system control in a page, no tap target and no built label in a screen |
| `FirstUserTests` | every role, token, case, modifier and component of the folder has a user in the app. A test, a document, a preview and a Debug-only line are not users |
| `AssetSymbolClashTests` | no role takes the name the build generates for a colour set; every colour set has a role that reads it, or a pending entry |
| `LedgerTests` | every name of the folder has one row, in order, and the first user of a row uses its name; a colour row gives the values of its colour set, a token row the value in the code, and a symbol row the system symbol of its case; a planned row of the ledger has one owner and is not built yet; the recipes name files git tracks; "Colour sets with no reader yet" names the colour sets that the pending list gives no reader; the lines of the chapter on components name pieces of the folder, and every file of the folder that holds a control has a line in the table that names a view the file declares (the table of "Use a component, never build one in a screen"); every piece of the folder that sets a height of its own is named in `TappableRowTests` or `ActionButtonTests`, or listed under "Pieces whose height no Mac test measures" with the reason. Review holds the other cells |
| `ContrastPairsTests` | every pair listed in `docs/design/contrast-pairs.json` reaches its floor in each appearance it is computed in (see "Contrast"), or is listed as pending with its issue; every colour role is in a pair; the ratios of the document are the computed ones |
| `SymbolNamesTests` | `Symbols.swift` holds symbol names only, one for each role |
| `ControlLabelsTests` | the reader of labels finds the label of every kind of control, and only the label |
| `ContributorSentenceTests` | the rule for contributors, a sentence that the message of the family `systemControl` gives, has the same words in every file that holds it, and each file of the check's list holds as many copies as the list gives it |
| `AccentColorTests` | no colour of the app's code is the system's blue |
| `AccentOnActionsTests` | the accent marks only what acts |
| `ButtonLabelStyleTests` | no hierarchical style in the label of a button, which a button draws in its tint; no status line and no footer text style there either |
| `FilledControlColourTests` | white reads on the fill of every filled control |
| `PasteFillColourTests` | white reads on the fill of the paste button |
| `CopyPillTests` | the pill that copies a text is a line with its word beside its symbol, in a row of a list |
| `CopyRowTests` | the row of a phrase to copy keeps its height once the phrase is copied, and fills the width |
| `StringCatalogTests` | every string literal of a screen is a key of the string catalog |

A **family** is one kind of look value that `LookValuesTests` refuses. A line that a family finds is a hit.

| Family | A hit is |
|---|---|
| `type` | a font, a weight, a design or a text case outside `Typography.swift` (and the sized symbol of `Glyph.swift`) |
| `colour` | a hue, a colour built from numbers or from a name, a platform colour, a colour set or a generated colour name outside `Colours.swift` and `FilledControl.swift` |
| `number` | a number other than 0 and 1 in a screen; in the folder, a number that is not on a `static let` line or in the home file of its kind |
| `motion` | an animation, a transition or a read of Reduce Motion outside `Motion.swift` |
| `surface` | a shadow, glass, a material, a gradient, a capsule, the dress or the smallest height of a list row, or the shape or the size of a control, in a screen |
| `control` | a control style in a screen: a picker, button, label, list or toggle style. `formStyle(.grouped)` and `navigationSplitViewStyle(.balanced)` say what a screen is, and stay legal with those values |
| `textSize` | in a screen: a read of the text size, a comparison of a text size, a measure scaled by the text size (`@ScaledMetric`, `UIFontMetrics`), or a layout type that switches by it (`AnyLayout`, `ViewThatFits`) |
| `clamp` | a limit on lines or on the text size in a screen |
| `symbol` | the name of a system symbol (`systemName:`, `systemImage:`) outside `Symbols.swift` |
| `tone` | two cases of `Tone` that show the same symbol: the system names of their roles are compared, so two roles of one system symbol count, and each role must be one that `Symbols.swift` names. The check reads the text of two switches (`var symbol: Symbol` in `Tone.swift`, `name` in `Symbols.swift`), so it does not see what other code does to what they return: `ToneTests` asks the code itself, on the Mac, for the symbol name of each tone. How a name becomes a picture is seen by neither (the initialisers of `Symbols.swift`, a view that gives a tone a symbol without `Tone.symbol`), and review holds it |
| `systemControl` | a system control in a page: the name of a `Button`, a `NavigationLink`, a `Toggle`, a `Picker`, a `Menu`, a field or another control of the closed list, outside the folder, that does not stand in a bar, a menu, a swipe action, a context menu, an alert, a confirmation dialog, the menu bar of the Mac, the suggestions of a search field, the accessibility actions or the accessibility representation; a control in a sheet, a popover, a cover, an inspector or the destination of a navigation that opens from such a place; and a declaration of a screen that has the name of such a place |
| `tapTarget` | a tap target built in a screen: a use of `TapTarget`, a tap shape, a gesture, the button trait for VoiceOver, or a smallest height or width in a frame on a piece that takes a tap |
| `label` | the label of a control, written in a screen, that holds a stack, an image, a shape, a view that repeats (`ForEach`), a modifier that dresses or places (a frame, a padding, an overlay and the like), a view declared in a screen, texts joined with a plus sign or by interpolation, or an open slot of the folder in the label of a system control; a label that holds more than one view; a label that is a name to which the file gives no body to read (a stored property, a parameter, a name of another file) |
| `colourSet` | a colour set that no role reads (`AssetSymbolClashTests` counts it) |

A piece takes a tap when its file holds a control, or calls a piece that takes a tap. The set is read by file: every
view of such a file is in it, also one that takes no tap, such as `FieldLabel`. A view that takes no tap and needs a
smallest height in a screen gets a file of its own.

The unit tests of the components run on a Mac, in `PrestoCVNextTests/DesignSystem`.

| Test | What it holds |
|---|---|
| `ActionButtonTests` | a button with a bezel is never under the smallest tap target, at every text size |
| `PageRowColourTests` | the texts of a page row are drawn as text, not in the tint |
| `ListRowColourTests` | the texts of a list row are drawn as text in a list of the sidebar style, in light and in dark |
| `SelectionWashTests` | the selected row of a list stands on a light wash of the accent, and its lines are text, in light and in dark |
| `ListRowTests` | VoiceOver reads a list row as one element, the title first, with its note in the language the screen shows; a detail that is empty takes no line |
| `QuietCapsuleButtonTests`, `WholeWordsTextSizeTests`, `WordFitTests` | a text never breaks inside a word |
| `QuietCapsulePairTests`, `CVCardButtonsTests` | the two buttons of a card stand side by side only while both titles fit on one line, and show their symbols together or not at all; at the default text size they stay side by side |
| `ReadableMarginsTests` | the margins that centre a readable column |
| `ReadableScrollContentTests` | the rows of a form follow the width of its window, narrow and wide |
| `FieldNoteInFormTests` | a note under a field keeps the height its lines need |
| `SymbolTests` | the system has a symbol for every role |
| `GlyphTests` | a glyph has its size at the default text size and grows with the text |
| `StatusLineTests` | a status line shows its mark in colour and its words, in the grey the CV list drew, in a sidebar list as on a page |
| `ToneTests` | no two tones show the same symbol, beyond the pairs an issue will part |
| `TappableRowTests` | the rows that take a tap and set their own height (a `ListRow` too, whose list takes the tap), the value menu in each form and the button laid over content are at least a tap target tall at every text size; with `ActionButtonTests`, which measures `ActionButton`, it measures every piece that takes a tap and sets its own height, except the pieces listed under "Pieces whose height no Mac test measures"; the system's list sizes a `PageLinkRow` |
| `SideBySideTests` | pieces stand side by side at the default text size, and one under the other at an accessibility size |

The checks read text, and they have limits. They cannot follow a value through a local constant. They cannot see one
piece built under two names, a row of plain text built from stacks in a screen, or a second copy of a layout. A
reviewer looks for those: see "Use a component, never build one in a screen".

A failure says what to do. The table gives the start of each message.

| The message | What it means | What to do |
|---|---|---|
| `<file>:<line>`: a `<family>` value in a screen | A new look value stands in a screen. | Use a role or a component. If none fits, add one with this line as its first user. |
| The exception files count `<n>` `<family>` hits in `<file>`; the file has `<m>` | A listed file gained or lost a line of that kind. | Move the new value into the folder. If a line went, lower the count. A pending count never rises. |
| `<file>` has no `<family>` hit any more | An entry covers nothing. | Remove the entry from the file the message names. |
| Pending look exceptions grew | A pair of family and issue has more hits than on the target branch. | Move the value into the folder. Only the pull request that adds a family may add pending entries for it. |
| The target ref `<ref>` is not in this checkout | The pending list cannot be compared. | Fetch the ref, for example `git fetch origin main`, and run again. |
| `<name>` (`<file>:<line>`) has no user in the app | A role or a component has no user in a screen. | Use it in a screen in the same pull request, or remove it. |
| `<name>` is declared in `<file>` and has no row in docs/design/design-system.md | This document misses a name. | Add its row to the table of its kind. |
| The row `<name>` names nothing the folder declares | A row outlived its name. | Remove the row, or correct the name. |
| `<name>` has two rows | A name stands in two rows, in one table or in two. | Keep one row. |
| The first user of `<name>`, `<path>`, does not use it | The file in the last cell of the row no longer uses the name. | Name a file of the app that uses it. |
| `<name>`: the document says `<hex>` for `<appearance>` | A hex cell of the colour table differs from the colour set. | Correct the cell. |
| `<name>`: the document says `<a>`, the code says `<b>`. | The value of a token, or the system name of a symbol, differs between this document and the folder. | Correct the cell, or the code. |
| The recipe names `<path>`, which is not in the repository | A recipe of "How to change the look" names a file that moved or went. | Correct the path. |
| `Typography.swift:<line>`: a font with a fixed size | A type role would not follow the person's text size. | Build the role on a text style, or give the size a `relativeTo:`. |
| `Typography.swift:<line>`: a font built from a platform font | A type role built on a font of UIKit, AppKit or Core Text, or on `Font(…)`, names no text style. | Build the role on a text style. |
| The ledger row `<name>` needs one owner ticket | A planned piece has no owner, or two. | Give the row one issue. |
| `<name>` is planned in the ledger (owner #`<n>`) and is declared in `<file>` | A planned piece was built. | In the folder: turn its row to landed, or remove it, and add the row of the piece to the table of its kind. In a screen: move the piece into the folder. |
| `<file>:<line>`: `<name>` takes a `<type>` | A component takes a raw look value. | Take a role instead: a case or a token. |
| `<type>` conforms to `<protocol>` outside PrestoCVNext/DesignSystem | A style, a shape or a layout is declared in a screen. | Declare it in the folder. |
| The permanent exception for `<file>` (`<family>`) cites ADR `<adr>`, which does not exist | A permanent entry rests on no decision record. | Give the number of a record of `docs/architecture/adr`. |
| The pending exception for `<file>` (`<family>`) needs the issue that will remove it | A pending entry has no issue. | Give the entry its issue. |
| The role `<name>` … has the name the build generates for the colour set `<set>` | The Mac build would fail on a name declared twice. | Name the role for what it marks. |
| The colour set `<set>` has no reader | No role reads the colour set. | Give it a role, delete it, or list it in `docs/design/look-pending.json` with its issue. |
| The colour set `<set>` has no reader, and "Colour sets with no reader yet" in docs/design/design-system.md has no bullet for it | A pending entry of `docs/design/look-pending.json` lists a set that this document does not name. | Add its bullet under "Colour sets with no reader yet". |
| "Colour sets with no reader yet" names `<set>`, which docs/design/look-pending.json does not list as having no reader | A bullet outlived its entry: the set has a reader now, or is gone. | Remove the bullet. |
| The rows under "`<heading>`" are not in order: `<b>` must stand before `<a>` | Two rows of a table are out of order. | Sort the rows by name, compared in lower case, character by character. |
| `.github/CODEOWNERS` has no line that gives `/docs/design/look-exceptions.json` an owner | GitHub would not ask for a review of a change to the permanent exceptions. | Put the line back, with its owner. |
| `Tone.<a>` and `Tone.<b>` show the same symbol | Two tones differ by colour alone. | Give the tone its own symbol. |
| `<file>` has no `switch` of `var symbol: Symbol` with a case line the check reads | The check cannot read the symbols of the tones, so it would find no two tones alike whatever they show. | Keep the symbol of each tone in that switch, as `case .problem: Symbol.alert`, or change the check with the file. |
| `<file>:<line>`: the check cannot read all of this line of the `switch` of `var symbol: Symbol` | The check reads that switch in one form only: `case`, the names of the tones, a colon and a role of `Symbol`, and nothing more. This line holds something else, so it cannot tell which symbol the tones of the switch show. | Write each case as `case .<tone>: Symbol.<role>`, or change the check with the file. |
| `<file>:<line>`: `Symbol.<role>` is not a role that `PrestoCVNext/DesignSystem/Symbols.swift` names | The check finds the symbol of a tone through the line of its role in `Symbols.swift`. This role has no such line (a static member of `Symbol` in an extension, say), so the check cannot tell which symbol the tone shows. When it cannot read `Symbols.swift` at all, every case line fails. | Name a case of `Symbol` on the line, or change the check with the file. |
| `Symbols.swift:<line>`: a string outside `name` | `Symbols.swift` holds something that is not a symbol name. | Move it out of that file. |
| `Symbols.swift:<line>`: `<text>` is not the name of a system symbol | A name in `name` is not written as the name of a system symbol: lower-case words joined by dots. | Write the name of the system symbol. |
| The role `<role>` needs exactly one name in `Symbol.name` | A role has no line `case .<role>: "<name>"` in `name`, or two. | Give the role one such line. |
| `<file>:<line>`: `<control>` in a page | A system control stands in a page. In a page you write no system control: a row, a button, a switch, a menu and a field come from the folder. You write Button only in a bar, a menu, a swipe action or a dialog. | Use the component the chapter "Use a component, never build one in a screen" names. If none fits, add the component, or a case of one, in this pull request, with this screen as its first user. A member that only a bar, a menu, a swipe action or a dialog uses must be a computed property or a function, used by its bare name, and its name must be the only one of that name in the file. |
| `<file>:<line>`: `<name>` is declared in a screen and has the name of a place where the system draws controls | The check reads that word as the system's call. | Give the declaration another name. |
| The permanent exception for `<file>` (`<family>`) has the kind `<kind>` | A permanent entry has no kind of the closed list, or a kind that its family does not take. | Give the entry one of the six kinds. In the families of rows and buttons only `behaviour` and `standIn` are taken. |
| `<file>:<line>`: a tap target built in a screen | A screen builds a piece that takes a tap. | Use the component the chapter "Use a component, never build one in a screen" names, or add one. |
| `<file>:<line>`: the label of `<control>` is built in a screen | The label holds a stack, an image, a shape, a frame or a padding. | Use a row or a button of the folder, or add one. |
| `<file>:<line>`: the label of `<control>` holds `<n>` views | Two views side by side in a label are a row built in a screen. | Use `NameAndValue` inside the label of a row of the folder, or add the component. |
| `<file>:<line>`: the label of `<control>` is `<name>`, and this file gives `<name>` no body to read | The label comes from a stored property, a parameter or another file, and the check cannot read it. | Write the label as words, or as a computed property or a function of this file. A screen declares no wrapper around a row or a button of the folder: take the component itself. |
| `<file>:<line>`: a screen reads the text size, switches a layout by it, or scales a measure by it | A screen switches a layout by the text size, or scales a number by it. | Use `SideBySide`, `NameAndValue`, `sheetDetents()`, `Glyph` or a row of the folder. |
| `<file>` holds a `<control>`, and no line of the table … names a piece it declares | A file of the folder that holds a control has no line in the table that names a view the file declares. | Add its line. |
| The table "Use a component, never build one in a screen" names `<name>`, which PrestoCVNext/DesignSystem does not declare | A line of the table names a piece the folder does not have, or a control a screen may not write itself. | Correct the name, or add the piece to the folder. |
| `<file>` is in the allowed list of ButtonLabelStyleTests and has no hierarchical style in a label any more | An entry of the list covers nothing, and would hide the next hit in that file. | Remove the entry. |
| `<file>:<line>`: a status line or the footer text style in the label of a button | Both take a hierarchical style, which a button draws in its tint. | Use a colour (`Color.secondary`) in a label that must read as text. |
| A hierarchical style in a button's label takes the button's tint | Text the person wrote reads as a button. | Use `Color.primary` or `Color.secondary`, or `.tint(.primary)` on the button. |
| `<file>` sets `TapTarget.minimumHeight` and declares `<view>`, which neither TappableRowTests nor ActionButtonTests names | A piece of the folder sets a height of its own, and no Mac test measures it. | Name the view in `TappableRowTests` or `ActionButtonTests`, or list its file under "Pieces whose height no Mac test measures" with the reason. |
| "Pieces whose height no Mac test measures" names `<file>`, which needs no exception | A bullet of that list names a file that sets no height of its own, or whose views a Mac test names. | Remove the bullet. |
| "Pieces whose height no Mac test measures" names `<file>` with no reason | A bullet of that list names a file and does not say why no Mac test measures it. | Write the reason after the file and a colon. |
| `<file>`: a copy of the rule for contributors differs from the message of the family systemControl | A copy of the rule for contributors has other words than the message of the check. | Write the words of the message, or change the message and every copy in the same pull request. |
| `<file>` holds `<n>` copy or copies of the rule for contributors, and `ContributorSentenceTests.knownCopies` gives it `<m>` | A copy of the rule for contributors went from the file, or one more stands there. | Put back the copy that went, or change the number in the list in the same pull request. |
| `ButtonPressTests.designSystemStyles` names `<style>`, which no file of PrestoCVNext/DesignSystem declares as a button style | The list of styles that keep a pressed control opaque names a style that no file of the folder declares as a `ButtonStyle` or a `PrimitiveButtonStyle`. | Remove it from the list, or declare the style in PrestoCVNext/DesignSystem. |
| `<pair>`: `<foreground>` on `<background>` reaches `<ratio>`:1 in `<appearance>`; the floor is `<floor>`:1 | A pair is under its floor. | Change the colour set. If the pair fails on a screen of today that a ticket will change, list it under `pending` with that issue. |
| `<pair>` now reaches its floor in every appearance: remove it from `pending` | A pending pair passes. | Move the pair from `pending` to `pairs` in `docs/design/contrast-pairs.json`, and turn its State cell to "passes". |
| The colour role `<role>` is in no pair of docs/design/contrast-pairs.json | A colour role has no pair. | Add the pair of the role and its ground, with a row in the table of "Contrast". |
| The colour set `<set>` has no dark value and no reason in `oneValue` | A colour set has one value. | Give the set a dark value, or name it in `oneValue` with the reason. |
| docs/design/design-system.md says `<a>`:1 for `<pair>` in `<appearance>`; the colours give `<b>`:1 | A cell of the table of "Contrast" is old. | Correct the cell. |
| docs/design/contrast-pairs.json:`<line>`: … | The data file is not in its one form, or names a colour, a role or a colour set that does not exist, or keeps a colour of the system or a reason that nothing needs. | Correct the line; the message says what the file takes there. |
| The colour set `<set>` cannot be placed in the four appearances | The check computes a colour set whose values are in `srgb` with the alpha 1, with one value for any appearance and at most one each for dark, more contrast, and dark with more contrast. This set has another form. | Give the set that form. |
| The colour set `<set>` cannot be read | The `Contents.json` of a colour set that a pair or a role names cannot be read, or a value has no red, green, blue or alpha written `0xNN` or as a decimal from 0 to 1 with a point (a gray value has no red). | Correct the file of the set. |
| docs/design/design-system.md needs one heading `## Contrast` with the table of pairs under it | The part "Contrast" is missing, stands twice, or has no table. | Keep one heading `## Contrast`, with the table of pairs under it. |
| docs/design/design-system.md:`<line>`: the table of pairs under `## Contrast` does not take this line | A line of the table is not a row of eight cells with the name of a pair alone in backticks, its header or its separator is not the one of the table, a line right under the last row is no row (a list item, a heading of a lower level, a fence), or a second table stands in the part. | Write the row in the form of the others, or move the line out of the part. |
| `<pair>` has `<n>` rows in the table of "Contrast" and `<m>` pairs in docs/design/contrast-pairs.json | A pair has no row or two, or a row names no pair. | Give each pair one row. |
| docs/design/design-system.md says `<a>` for the floor of `<pair>`, or for the state of `<pair>` | The Floor or the State cell of a row differs from the data file. | Correct the cell. |

## Exceptions

An exception is a line that a family of `LookValuesTests` refuses and that may stay. It is listed, counted and
explained. An exception is permanent or pending, and each kind has its file.

- **Permanent**, in `docs/design/look-exceptions.json`. An entry has `file`, `family`, `hits`, `kind`, `reason` and
  `adr`, the number of the decision record it rests on. The kinds are a closed list of six: `sample`, the CV's own
  content drawn as a sample; `shim`, a platform shim that sets a value on a system control, or gives the system's
  value for each platform; `fact`, a fact or a computation that chooses no look value; `systemAnimation`, the system's
  default animation; `behaviour`, a behaviour that is not a look, such as a layer that takes every touch, the system's
  paste button, or handing the text size to the presentation layer; `standIn`, a stand-in of a system sheet that only
  the UI tests show. Every entry names its kind.
- **Pending**, in `docs/design/look-pending.json`. An entry has `file`, `family`, `hits` and `issue`, the issue that
  will remove it. The file also holds `families`, the list of the families the check knows.

### What holds the permanent list

No check fails when the permanent list grows. Four things hold it:

1. `exceptionsAreWellFormed` of `LookValuesTests` refuses a permanent entry without a kind of the closed list. In the
   families that read how a screen is built, an entry is permanent only with the kind `behaviour` or `standIn`.
2. `.github/CODEOWNERS` makes GitHub ask the maintainer for a review of a change to the file. That is a request and a
   convention, not a gate. `theOwnerReviewsThePermanentList` of `LookValuesTests` keeps the line that asks.
3. A pull request that adds or changes a permanent entry says so in the first lines of its text.
4. The list "What a reviewer checks, because no check can" holds the question: "A new permanent entry: is its reason
   a behaviour, and could a component give it instead?"

A new kind needs a decision record that supersedes ADR 0044.


The rules:

- `hits` equals the real count: the number of lines of the file that the family finds. A file and a family may have a
  permanent entry and pending entries; their sum is compared. So a new line of the same kind in a listed file fails,
  and an entry whose line has gone fails too.
- The pending list may only shrink against the target branch. The totals are compared for each pair of family and
  issue, so a file that is renamed or split passes.
- A new family may bring pending entries only in the pull request that adds its name to `families`.
- A colour set that no role reads is a pending entry of the family `colourSet`.
- Two tones that show the same symbol are a pending entry of the family `tone`, for
  `PrestoCVNext/DesignSystem/Tone.swift`.

How the comparison with the target branch runs:

- `Tools/check-linux.sh origin/main`, and the check that runs on a Mac for a pull request, give the target in the
  variable `PRESTOCV_TARGET_REF`.
- A plain `swift test` does not set it. Then nothing is compared, and the other rules still run.
- When it is set and the ref is not in the checkout, the test fails and says what to fetch. It never passes in
  silence.
- When the target branch has no `docs/design/look-pending.json`, nothing is compared.

For the families `systemControl`, `tapTarget`, `label` and `textSize` an exception is permanent only when its kind is
`behaviour` or `standIn`. A row or a button that a screen builds for its look is never permanent.

To add an exception, see "How to add a role or a component".

## How to add a role or a component

**A role** (a font, a colour, a token, a symbol, an animation, a surface).

1. A role is born with its first user. The pull request that needs it adds the static, the token or the case, uses it
   in a screen and adds its row to this document. `FirstUserTests` and `LedgerTests` fail otherwise.
2. Look first. If a role with the same meaning exists, use it. Two meanings may share a value (`confirm`, `copied` and
   `selected` are three roles over one checkmark). One meaning never has two names.
3. Name a role for what it marks, never for how it looks: `statusCaution`, not a hue word; `lead`, not a size.
4. A colour of our own is a colour set with a light and a dark value, or with one value on purpose, with its reason
   in `oneValue` of `docs/design/contrast-pairs.json`, a role in `PrestoCVNext/DesignSystem/Colours.swift` that reads
   it through `Color(ColorResource(name:bundle:))`, and a pair in that file with its row in the part "Contrast". The
   role's name differs from the name the build generates for the set (`AssetSymbolClashTests`). Its row holds the hex
   values of the set.
5. A font role is built on a system text style, so that it follows the person's text size (`typeFollowsTheTextSize` of
   `LookValuesTests`).
6. When the last user leaves, the role leaves in the same pull request, with its row.

**A component.**

1. A piece that takes a tap is born in the folder. A screen that needs a row, a button or another piece that takes a
   tap, and that no component gives, adds it to the folder in the same pull request: a new component, or a new case or
   form of one that exists. That screen is its first user. The pull request adds the piece's row to the table of
   components and its line to the table of the chapter "Use a component, never build one in a screen". It is never
   built in a screen first, not even for one use: the family `systemControl` fails a system control that a page
   writes, the families `tapTarget` and `label` fail a tap target and a label that a screen builds, and `LedgerTests`
   fails a file of the folder that holds a control and has no line in that table that names a view the file declares.
2. A piece that takes no tap is born at the second copy. Its first use may live in its feature. The pull request that
   would write the second copy moves it into the folder. The checks cannot see such a copy: the reviewer's list of the
   chapter names it. A piece that two tickets need is in the ledger from the start, with one owner.
3. A component takes roles and words, never values (`aComponentTakesRoles` of `LookValuesTests`). A variant is an enum
   case that lands with its user (`ButtonEmphasis`, `Tone`, `Glyph.Size`, `ScreenInset`, `SideBySidePieces`,
   `SheetBarButton`, `ValueMenuForm`). A component has one form with a named case, not one initialiser or one
   modifier for each variant: `sheetTitleBar(_:button:words:actionIdentifier:action:)` takes `.cancel`, `.done` or
   `.close`. Fixed words are a key or a string resource, never a `Text` that the caller builds. Two parameters are a
   `Text` on purpose: the title of `sheetTitleBar` and the level of `PageRow`. A component has no default closure
   parameter (R17): use overloads, as `ActionButton` and `ActionRow` do.
4. Words and identifiers stay with the caller (R13). The string check reads every literal of a screen as a key,
   whatever component takes it. An identifier handed to a component stands under an argument label that
   `nonTextArguments` of `Tools/SourceChecks/Tests/SourceChecksTests/Localization/StringChecks.swift` lists, such as
   `actionIdentifier:`. Under any other label it is read as text and fails.
5. A label handed to a component follows the rule of every label: words, words with a symbol, or one view of the
   folder. A component that takes a label closure is read by the family `label` the day it lands.
6. A component owns its accessibility: the layout at the accessibility text sizes, the smallest tap target, what
   VoiceOver reads, Reduce Motion. A component with such behaviour gets a unit test in
   `PrestoCVNextTests/DesignSystem`; one that sets its own height (`TapTarget.minimumHeight`) is named in
   `TappableRowTests` or `ActionButtonTests`, or its file stands under "Pieces whose height no Mac test measures" with
   the reason (`LedgerTests`).
7. A new type has a specific name, such as `PageRow` or `FieldNote`: never a bare `Row`, `Line`, `Size`, `Fill` or
   `Column`. Check the name against the whole repository first (`git grep`).
8. A preview stays allowed beside its view, under `#if DEBUG`. It is never a first user. The checks read a preview
   like any other code of its file, with no skip: a preview shows screens and components only.
9. A ticket that needs a piece it does not own waits for the first pull request of the ticket that owns it. If the
   order of tickets changes, one line of the ledger moves the piece to the ticket that now comes first.

**A family** (a new rule of the checks).

1. A new family or a new pattern lands with its planted samples, and with every hit of today either moved into the
   folder or listed.
2. It may bring pending entries only in the pull request that adds its name to `families` in
   `docs/design/look-pending.json`. After that pull request its entries may only shrink, like the others.
3. When a component takes over a pattern, the same pull request removes the pattern's pending entries for the screens
   it converts.

**An exception.**

1. A pending entry names the issue that will remove it. A ticket removes the entries it owns before it closes. An
   entry keeps the issue it was listed under.
2. A permanent entry names its kind, one of the six of "Exceptions", and cites the decision record. GitHub asks the
   maintainer for a review of it; the pull request says in the first lines of its text that it adds or changes a
   permanent entry. In the families `systemControl`, `tapTarget`, `label` and `textSize` an entry is permanent only
   with the kind `behaviour` or `standIn`: a row or a button that a screen builds for its look is never permanent.
3. `hits` is exact. A new line of the same kind in a listed file is a failure, not a silent pass. To add a line to a
   permanent entry, raise its count, and say so in the first lines of the pull request. A pending count never rises.

## How to change the look

Each recipe names the files to edit and what proves the change. The test of the design is that no Swift file of a
screen changes: check it with `git diff --stat`. Each recipe also says what it does not reach yet: a screen with
pending entries in `docs/design/look-pending.json` keeps its old lines until its issue moves them. Every recipe ends
with a look at the screens it touches, in light and in dark, on an iPhone and on an iPad. That look is the screen walk
([docs/ci.md, "The screen walk"](../ci.md#the-screen-walk)): a walk of the commit before the change and a walk of the
change, compared picture by picture, and the pull request shows the pictures that changed. Where a recipe names stops
of the walk, they are the pictures that show what it changes.

### Another accent colour

| Edit | Where |
|---|---|
| the accent, in its four appearances | `PrestoCV/Assets.xcassets/AccentColor.colorset/Contents.json` |
| the deep fill under the system's white labels | `PrestoCV/Assets.xcassets/FilledControlFill.colorset/Contents.json` |
| the deep accent of a bordered button's label and of the keyboard bar's Done | `PrestoCV/Assets.xcassets/BorderedLabelText.colorset/Contents.json` |
| the hex cells of the colour table, and the ratios | `docs/design/design-system.md`; the table of `docs/design/app-icon.md` |

What proves it: `FilledControlColourTests` (white reads on the fill), `ContrastPairsTests` (every pair of
`docs/design/contrast-pairs.json` with the accent, in each appearance both of its colours have; a pending pair that now
passes must leave the list), `LedgerTests` (the hex cells of this document equal the colour sets),
`AccentOnActionsTests` (unchanged: the accent still marks only what acts). No Swift file changes. The new colour shows
on every screen that has a control in the tint: in the walk, for example, the ways to start (`01a-firstrun`), the
export sheet (`05a-export`) and the ring of the chosen look (`05c-export-look`).

### Another corner and spacing rhythm

| Edit | Where |
|---|---|
| the corner of buttons | `CornerRadius.control` in `PrestoCVNext/DesignSystem/Tokens.swift`; `ButtonBorderShape.action` follows it |
| the corner of boxes and of small pages | `CornerRadius.box`, `CornerRadius.page` |
| the gaps | `Spacing.tight`, `Spacing.small`, `Spacing.medium`, `Spacing.large`; the two insets of a screen follow through `ScreenInset` |
| the values of the token table | `docs/design/design-system.md` |

What proves it: the family `number` of `LookValuesTests` (no screen holds a number of its own, so nothing is left
behind but the entries of `docs/design/look-pending.json`), `ActionButtonTests` and the other unit tests at the
largest text size. `LedgerTests` compares each plain number of the token table with `Tokens.swift`, so a cell that was
not corrected fails. One
token depends on the gaps by arithmetic: read the comment above `LookTile` in `Tokens.swift` again when
`Spacing.small` or `Spacing.medium` changes. On iOS 26 the default shape of a bordered button may be a capsule;
`ButtonBorderShape.action` is what keeps the app's buttons on the token.

### Another typeface

A typeface is two places, and only a look at every screen proves it: the whole walk, at both text sizes.

| Edit | Where |
|---|---|
| each role, built on the new face with a size that follows a text style: `.custom("Name", size: 22, relativeTo: .title2)` | `PrestoCVNext/DesignSystem/Typography.swift` |
| one default font for text that names no role, set once at the root: `.font(.bodyText)` | `PrestoCVNext/App/RootView.swift` |
| the font files and their entry in the property list of the app | `PrestoCV/Info.plist` |
| the licence notice of the typeface | `PrestoCVNext/Resources/Licences.json` |

The root line is not in the app today: it has no user until a typeface is chosen, and it could move pixels.
`figure()` and `barAction()` keep the font of their place, so they follow the root font. What proves it:
`typeFollowsTheTextSize` (no fixed size in `Typography.swift`), the family `type` (no screen names a font of its own)
and `LicenceNoticesTests`. Text that keeps the system's face is drawn by the system: see "What the system decides". A
root font is not provably neutral for the system's controls, so this recipe is never merged without a look at every
screen. The walk shows the system's controls in menus (`02d-list-menu`, `03e-editor-skill-level-menu`), an alert
(`02e-list-rename-alert`), the keyboard (`03f-editor-keyboard`) and the share sheet (`05g-system-share-sheet`).

### A new kind of notice

| Edit | Where |
|---|---|
| one case, with its symbol, its colour, the colour of its tile and its word | `PrestoCVNext/DesignSystem/Tone.swift` |
| the symbol, if no role fits: one case and one name | `PrestoCVNext/DesignSystem/Symbols.swift` |
| the colour, if no role fits: one role, and a colour set when the colour is ours | `PrestoCVNext/DesignSystem/Colours.swift`, `PrestoCV/Assets.xcassets` |
| the tile's colour, if no case fits: one case of `TileColour`, its role and its colour set | `PrestoCVNext/DesignSystem/SymbolTile.swift`, `PrestoCVNext/DesignSystem/Colours.swift`, `PrestoCV/Assets.xcassets` |
| the word VoiceOver reads for the tile, in each of the app's languages | `PrestoCVNext/Resources/Localizable.xcstrings` |
| the pairs of the mark on its ground, of the white symbol on the tile and of the tile on the card | `docs/design/contrast-pairs.json` |
| the rows | `docs/design/design-system.md` |
| the first user: the screen that shows the new notice, and the tone its view model names | one file under `PrestoCVNext/Features`, one case of `NoticeTone` in `PrestoCVApp/Sources/PrestoCVPresentation` |

What proves it: `aToneNeverDiffersByColourAlone` of `LookValuesTests` (the new tone has its own symbol),
`FirstUserTests` (the case and its roles have a user), `ContrastPairsTests` (the mark reaches 3:1), `SymbolTests` on
the Mac (the symbol exists), `ToneTests` on the Mac (no two tones show the same symbol) and `StatusLineTests`. No
other screen changes.

### Give every row a symbol tile in front

The tile comes into a row by the screen's word, and the folder draws it: a row shows a tile only when its screen
names a tile colour. `PageLinkRow` and `LinkRow` have the form (`TiledWords`), with the settings as its first user, and
`ActionRow` has it in a row of a form, with the import as its first user;
`ListRow` has its own (`ListRowLeading.tile`).

| Edit | Where |
|---|---|
| the form of a row that takes a symbol role and a tile colour | the row components: `PrestoCVNext/DesignSystem/ActionRow.swift`, `PrestoCVNext/DesignSystem/TickRow.swift`, `PrestoCVNext/DesignSystem/LinkRow.swift`, `PrestoCVNext/DesignSystem/PageLinkRow.swift`, `PrestoCVNext/DesignSystem/ListRow.swift`. The form lands with its first user |
| each row that gets a tile: its symbol role, if it has none, and its tile colour | the screen's file: one line for each row |
| a symbol that has no role yet | one case in `PrestoCVNext/DesignSystem/Symbols.swift`, and its row in the table of symbols |
| the colours of a tile and its sizes | `TileColour` and `TileSize` in the folder; a colour set for each colour of our own |
| the pair of the white symbol on each tile colour | `docs/design/contrast-pairs.json` |
| the rows of the new pieces | `docs/design/design-system.md` |

Two row components get no tile: `PageRow` shows the person's own text, and `SwitchRow` is a switch with its words. A design that wants a tile there adds the form in the same way.

What stays with the screen, and why: which symbol and which tile colour stand for a row say what the row is, so the
screen names them. How the tile is drawn (its corner, its size, the colour under the symbol) belongs to the folder,
and changes there for every row at once.

What proves it: `git diff --stat` shows one line for each row in the screens, and the files of the folder.
`SymbolTests` (a new symbol exists in the system). The
families `systemControl` and `label` of `LookValuesTests` (no screen can build a tile of its own: a control in a page,
an image, a shape or a frame in a label fails). `FirstUserTests` (the form and the tile have users).
`ContrastPairsTests` (the symbol reaches 3:1 on every tile colour).
`TappableRowTests` (a row with a tile that sets its own height is still a tap target at every text size; the system's
list sizes a `PageLinkRow`).

What it does not reach yet: the rows that are still listed as pending under `systemControl`, `tapTarget` or `label`.
After the work on rows and buttons these are in
`PrestoCVNext/Features/Shell/LegacyImportReportView.swift` and `PrestoCVNext/Features/Editor/EntryPage.swift`. The
pending list is the list to read: each entry names the ticket that moves its row.

### Make the picture of the app's icon again

The system gives an app no way to draw its own icon, so `AppCard` shows a picture of it. After a change of
`PrestoCV/PrestoCV.icon`, make the four pictures again on a Mac with the tool inside Xcode's Icon Composer, and round
nothing by hand: the tool draws the icon's own corners. For each appearance and scale:

```
"/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" \
  PrestoCV/PrestoCV.icon --export-image --output-file AppCardIcon@2x.png \
  --platform iOS --rendition Default --width 60 --height 60 --scale 2
```

`--rendition Default` gives the light pictures and `--rendition Dark` the dark ones, `--scale` is 2 and 3, and the files go
into `PrestoCV/Assets.xcassets/AppCardIcon.imageset/` under the names its `Contents.json` lists.

### Restyle every row and every button

| Edit | Where |
|---|---|
| the button with a bezel: its style for each emphasis, its shape, its size | `PrestoCVNext/DesignSystem/ActionButton.swift`; `ButtonBorderShape.action` and `CornerRadius.control` in `PrestoCVNext/DesignSystem/Tokens.swift` |
| the fill under a filled button's white label | `PrestoCV/Assets.xcassets/FilledControlFill.colorset/Contents.json` |
| the main action of a bar | `prominentBarButton()` in `PrestoCVNext/DesignSystem/Surfaces.swift` |
| the system's paste button: its label style, its tint, its shape, its size, its smallest height | `pasteButtonDress()` in `PrestoCVNext/DesignSystem/Surfaces.swift`; its fill in `PrestoCV/Assets.xcassets/PasteButtonFill.colorset/Contents.json` |
| a row that acts, picks, leaves the app, opens a page, stands in a list with a selection; a switch | the body of `PrestoCVNext/DesignSystem/ActionRow.swift`, `PrestoCVNext/DesignSystem/ListRow.swift`, `PrestoCVNext/DesignSystem/TickRow.swift`, `PrestoCVNext/DesignSystem/LinkRow.swift`, `PrestoCVNext/DesignSystem/PageRow.swift`, `PrestoCVNext/DesignSystem/PageLinkRow.swift`, `PrestoCVNext/DesignSystem/SwitchRow.swift` |
| the smallest height of everything that takes a tap | `TapTarget.minimumHeight` in `PrestoCVNext/DesignSystem/Tokens.swift` |
| the tick, the arrow and the chevron of a row | the roles `selected`, `opensOutside` and `opensPage` in `PrestoCVNext/DesignSystem/Symbols.swift` |
| a menu that carries its value: its style, its smallest height, whether its name shows, the colour of a quiet value | `PrestoCVNext/DesignSystem/ValueMenu.swift` |
| the symbol button over content, and the text size at which it stops growing | `PrestoCVNext/DesignSystem/OverlayIconButton.swift`; `OverlayButton.diameter` |
| the bar and the heights of a sheet | `PrestoCVNext/DesignSystem/SheetBar.swift` |
| how far apart side-by-side pieces stand, and when they stack | `PrestoCVNext/DesignSystem/SideBySide.swift` |
| when the two buttons of a card stand one under the other, and when they show their symbols | `PrestoCVNext/DesignSystem/QuietCapsulePair.swift` |
| the values and the rows that changed | `docs/design/design-system.md` |

What proves it: `git diff --stat` shows no file of a screen. `LookValuesTests`: no screen holds a system control in a
page, a tap target, a built label or a control style of its own, so nothing is left behind but the pending entries.
`FilledControlColourTests` and `PasteFillColourTests` (white reads on each fill), `ButtonLabelStyleTests` and
`AccentOnActionsTests` (a row's text still reads as text, the accent still marks only what acts),
`ActionButtonTests` and `TappableRowTests` at every text size, `SideBySideTests` at the default text size and at an
accessibility size.

What it does not reach yet, by file. Each line is a pending entry of `docs/design/look-pending.json`, with the ticket
that moves it:

- the line that stands in the place of the button of the report of the old app's CVs while it removes the old
  copies, as tall as a tap target, and the reads of the text size that move that button from the bar into the
  scroll at the accessibility text sizes: `PrestoCVNext/Features/Shell/LegacyImportReportView.swift`. No component
  pins a button under a scroll and moves it into the scroll at those sizes yet;
- the row that removes an entry: `PrestoCVNext/Features/Editor/EntryPage.swift`;
- the look of the export: `PrestoCVNext/DesignSystem/LookCard.swift` (it keeps a plain button style of its own) and
  `PrestoCVNext/DesignSystem/PagePreview.swift`;
- the row that opens and closes on the support page: `PrestoCVNext/Features/Settings/SupportView.swift`.

What it never reaches is what the system draws: the buttons of alerts, menus, swipe actions and bars. One sheet writes
its own bar, because its buttons depend on the state of the sheet:
`PrestoCVNext/Features/Shell/LegacyImportReportView.swift`.
See "What the system decides".

### Cards in place of rows

This recipe works once `rowDress(_:)` and `card()` of the ledger are in the folder beside `ListRow`.

| Edit | Where |
|---|---|
| one section of one screen: `.rowDress(.card)` on the section | the screen's file: one line |
| every section of the app: the default dress | the one line of the folder that sets the default of `rowDress` |
| how a card looks: its corner, its ground, its shadow | `card()` in the folder, `CornerRadius.card`, the colour roles `cardGround` and `plainCardGround` |

Two limits. A sheet, a popover and a toolbar item take the environment of the view they are attached to, so a sheet
opened from inside a section of cards would dress its own rows as cards: the component that roots a sheet
(`sheetTitleBar`) sets `.rowDress(.plain)`; the pull request that adds `rowDress(_:)` adds that line. A sheet that
writes its own bar does not pass through `sheetTitleBar`, so the same pull request sets the plain dress in it by hand:
today `PrestoCVNext/Features/Shell/LegacyImportReportView.swift`. The dress is
drawn by the outermost view of the row, so a row that is a button takes the dress outside its `Button`. The ticket
that first adds `rowDress(_:)` proves both on a real list, in light and in dark, before its row of the ledger turns to
landed. The stops of the walk that show both: the lists (`02a-list`, `07a-settings`); the sheets that must stay plain,
opened from a row of a section through `sheetTitleBar` (`06l-linkedin-guide`); and the sheet
that writes its own bar (`08b-legacy-report`).

What proves it: the rows of the section are not edited (`git diff --stat` shows one line in the screen),
`LookValuesTests` (the screen names a dress, not a corner, a shadow or a fill), and the unit test of `ListRow` in both
dresses.

## What the system decides

The roles reach what the app draws. The system draws the rest, and the app does not restyle it:

- the bars: the titles, the back button, the buttons of a toolbar, and the glass under them;
- the insets, the separators and the grounds of a form and of a list;
- menus, alerts, questions, the share sheet and the keyboard;
- the symbol of a swipe action, which is white whatever its fill;
- the words of the system's paste button, which are white on its tint;
- the label of a bordered button, which takes `borderedLabel`, or `borderedRemovalLabel` when it removes;
- the values of the system's colours (its red, its orange, its greys) and of its text styles;
- the font of text that names no role.

## The accessibility contract

A component owns the accessibility of its pattern, so that a screen cannot forget it.

| What | Who holds it |
|---|---|
| The person's text size | Every type role is built on a system text style (`typeFollowsTheTextSize`). A screen sets no limit on lines or on the text size (the family `clamp`). A text never breaks inside a word (`WholeWordsText`). |
| The largest text sizes | A component owns its layout there: `PageRow`, `LabeledField`, `InlineNotice`, `NoticeButtons`, `SideBySide`, `NameAndValue`, `QuietCapsulePair`, `sheetDetents()`. A screen does not read the text size or switch a layout by it (the family `textSize`). The components carry unit tests at the largest size. |
| VoiceOver | A component says what VoiceOver reads: `ScreenTitle` is a heading, `LoadingView` is one element, `LabeledField` reads its label and its note with the field. The words stay with the screen. |
| Contrast | Every pair listed in `docs/design/contrast-pairs.json` reaches its floor in each appearance it is computed in (see "Contrast"), or is listed as pending with its issue; every colour role is in a pair; the ratios of the document are the computed ones (`ContrastPairsTests`). White reads on the fills (`FilledControlColourTests`, `PasteFillColourTests`). A text inside a button reads as text (`ButtonLabelStyleTests`, `PageRowColourTests`). |
| Reduce Motion | `motion(_:value:)` shows a change at once when the person asked for less motion. A screen writes no animation of its own (the family `motion`). |
| Colour is never the only sign | A mark is a symbol with words: `FieldNote`, `StatusLine`. No two tones differ by colour alone, beyond the pairs the pending list counts: `aToneNeverDiffersByColourAlone` reads the text, `ToneTests` asks the code. |
| The smallest tap target | `TapTarget.minimumHeight`. `ActionButtonTests` measures the buttons with a bezel at every text size. See also under this table. |

A large symbol is a `Glyph`: it grows with the text size and VoiceOver skips it. A status line is one element for
VoiceOver, and its words say what its colour says.

The smallest tap target is held by the components that take a tap, and by no screen: `TappableRowTests` or
`ActionButtonTests` measures each one that sets its own height, at every text size, except the pieces listed under
"Pieces whose height no Mac test measures". A row that the system's list sizes, such as `PageLinkRow`, keeps the height
the list gives it. The switch between side by side and stacked at the largest text sizes is held by `SideBySide`.
