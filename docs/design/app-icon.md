# App icon

The app icon is `PrestoCV/PrestoCV.icon`, an Icon Composer file. `ASSETCATALOG_COMPILER_APPICON_NAME` in `PrestoCV.xcodeproj/project.xcproj` names it. Xcode builds every size and appearance from this one file, and the older images for earlier iOS releases too.

## The design

The icon shows a speech bubble and a CV page: the person describes themselves, and the words become a CV. A gold spark on the folded corner stands for the draft appearing.

| Layer (back to front) | File | Fill | In `icon.json` |
|---|---|---|---|
| Background | none | Mint `#00C8B3`; dark appearance `#0A403B` | `fill-specializations`: Icon Composer's automatic gradient from Mint, and from a deep teal in the dark appearance |
| 1 Bubble | `Assets/1_Bubble.svg` | Mint, dark variant `#00DAC3` | glass, opacity 0.55, translucent group |
| 2 Document | `Assets/2_Document.svg` | white | glass, opacity 0.4, translucent group with the fold |
| 3 Fold | `Assets/3_Fold.svg` | `#E6FFFB` | glass, opacity 0.85 |
| 4 CV headings | `Assets/4_CV_Headings.svg` | white | photo, name and section titles; no glass |
| 5 CV lines | `Assets/5_CV_Lines.svg` | white | opacity 0.75; no glass |
| 6 Spark | `Assets/6_Spark.svg` | Yellow `#FFCC00` | glass, own group |

The colours are Apple's system colours (Human Interface Guidelines, Color): Mint and Yellow.

## The accent colour in the app

The app's accent colour (`AccentColor` in `PrestoCV/Assets.xcassets`) uses the Mint values that pass contrast for text: `#008575` in light mode and `#00DAC3` in dark mode. With Increase Contrast it takes the system's own Mint for that setting: `#54DFCB` in dark mode, while light mode keeps `#008575`. It is the build's global accent, so the system's controls and the app's own `.tint` show one Mint. The roles of the app's own colours are listed in [the design system](design-system.md).

| Colour | Light | Dark | Light, Increase Contrast | Dark, Increase Contrast |
|---|---|---|---|---|
| `AccentColor` (the global accent, `.tint`) | `#008575` | `#00DAC3` | `#008575` | `#54DFCB` |
| `OnAccentColor` (`Color.accentInk`) | `#FFFFFF` | `#00201C` | `#FFFFFF` | `#00201C` |
| `SwipeActionColor` (`Color.swipeFill`) | `#008575` | `#008575` | `#008575` | `#008575` |
| `AccentPressedColor` (see [the design system](design-system.md#colour-sets-with-no-reader-yet)) | `#006A5E` | `#59E7D8` | `#006A5E` | `#90EADD` |
| `PasteButtonFill` (`Color.pasteButton`) | `#6C6C74` | `#3A3A3C` | `#6C6C74` | `#3A3A3C` |
| `FilledControlFill` (`Color.filledControl`) | `#008575` | `#008575` | `#008575` | `#008575` |

- **The ink on the accent and the fill of a swipe action.** The system draws white on the fill of a swipe action, and white on the bright accent of dark mode reaches about 1.8:1. So a swipe action that does not remove, such as Duplicate in the CV list, is filled with `SwipeActionColor`, the deep Mint in both modes, on which the white symbol reaches 4.55:1. The tick in the circle that marks the chosen design in the look picker is drawn in `OnAccentColor` on the accent: white in light mode, as before, and `#00201C` in dark mode, 9.66:1.
- **A colour set that waits for a reader.** `AccentPressedColor` was read by the old app, and no code of the app reads it now ([the design system](design-system.md#colour-sets-with-no-reader-yet)). It is the deep teal that #730 proposes for the labels of bordered buttons: #730 gives it a role or deletes it.
- **Filled controls of the app built from `PrestoCVNext/`.** The system draws the label of a filled button white whatever its fill, so a filled control fills with `FilledControlFill`, the deep Mint, in both modes: the bar's Done, Share and Import, and the way to take of a notice or a screen (`ActionButton`). A way that drops what the person made is never filled: it is bordered, in the system's red. Its label is the system's red (`ButtonRole.destructive`, never a colour of the app): about 3.3:1 on the grey of a grouped screen in light mode, which the system raises with Increase Contrast, and `NoticeEmphasisUITests` checks that it reads red.
- **The paste button.** The system's paste button draws its words in white on its tint and takes no button style. On the import it is a secondary action beside Import, filled in the bar, so it is filled with `PasteButtonFill`, a quiet grey, instead of the accent; `PasteFillColourTests` checks that white on it reaches 4.5:1.
- **No other blue.** No colour of the app is hard-coded to the system blue, purple or indigo.

| Pair | Light | Dark | Light, Increase Contrast | Dark, Increase Contrast |
|---|---|---|---|---|
| Label of a pressed primary button (`OnAccentColor` on `AccentPressedColor`) | 6.52:1 | 11.32:1 | 6.52:1 | 12.26:1 |
| Title of a pressed secondary button on a screen (`AccentPressedColor` on `systemBackground`) | 6.52:1 | 13.85:1 | 6.52:1 | 15.00:1 |
| Title of a pressed add button on a form row (`AccentPressedColor` on `secondarySystemGroupedBackground`) | 6.52:1 | 11.22:1 | 6.52:1 | 11.07:1 |

`Tools/SourceChecks/Tests/SourceChecksTests/DesignSystem/AccentColorTests.swift` checks that no colour of the new app's sources (`PrestoCVNext/`) is hard-coded to blue or purple. The table above keeps the pairs of the old app's `AccentPressedColor` for #730; the pairs the app shows today, the tick on the accent and the symbol of a swipe action among them, are in [the design system](design-system.md#contrast), where `ContrastPairsTests` computes them. `ButtonPressTests` keeps the scanner for `Button`, `NavigationLink`, `Menu` and `Link` drawn in the accent without a style of the design system, with small sources that show what it rejects and what it passes; it reads no app source now.

Text in the accent stays off the grey grouped background (`systemGroupedBackground`), where the light Mint falls below 4.5:1: on a list or a form it goes in the rows. The exception is the system's own glass, such as the buttons of a navigation bar, which the system draws over that background; there the contrast in light mode, a little under 4.5:1, is the system's.

## Rules the layers follow

These come from Apple's Human Interface Guidelines, App icons, and from "Creating your app icon using Icon Composer".

- **Canvas.** 1024 × 1024, square and unmasked: the system applies the rounded corners. The content stays centred.
- **Layers.** Flat, opaque vector shapes with crisp edges, named with a number from back to front, in at most four groups. There are no own highlights, shadows, glows, blurs or bevels: the system adds them.
- **Where the effects live.** The background, the opacity of each layer and the Liquid Glass settings live in `icon.json`, not in the SVGs.
- **Shapes.** Few, filled, overlapping shapes. No text, no hairlines, and no sharp corners: the spark's tips are rounded by a stroke of its own colour.
- **Appearances.** The dark, clear and tinted appearances keep the same shapes. The dark appearance has its own background, a deep teal (`#0A403B`) from Mint's hue, so the white page and the gold spark stand out on a dark Home Screen. The clear and tinted appearances are left to Icon Composer's automatic variants; customise them there if a check shows a problem.

## Changing the icon

1. Edit or replace an SVG in `Assets/`, keeping the 1024 × 1024 canvas and the number in the name.
2. Open `PrestoCV/PrestoCV.icon` in Icon Composer (Xcode > Open Developer Tool > Icon Composer). Check Default, Dark and Mono (clear and tinted, light and dark) on iOS, with the grid on, and at small preview sizes.
3. Save. Icon Composer rewrites `icon.json`, so commit both the SVGs and `icon.json`.
