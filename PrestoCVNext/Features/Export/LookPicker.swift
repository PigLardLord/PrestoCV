import PrestoCVPresentation
import SwiftUI

/// The look of the PDF, under its preview or beside it (#407, #699): one card with the design, then the colours, then
/// the fonts, each a row of look cards that scrolls sideways, with the chosen one ringed. The designs' row shows the one
/// in use first and a few more, and See all beside their title opens the page of all of them in the sheet's stack. A
/// tap goes to the sheet, which shows the choice at once, makes the PDF again and keeps the choice in the CV; a card the
/// row shows stays where it stands. A group that holds a choice from an earlier version says what choosing another
/// does. While the designs are being checked, a line under them says that more can join (#566): a design that joins
/// takes the end of the row and does not move the focus. VoiceOver hears one message when designs join and one when the
/// check ends, told by the export sheet (`ExportSheetView`), and the focus stays where it is.
struct LookPicker: View {
    let sheet: ExportSheetViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.large) {
            ForEach(sheet.lookPicker.groups, id: \.part) { group in
                LookGroup(group: group, pick: { sheet.pick($0) }, openAll: { sheet.openAllDesigns() })
            }
        }
        .card()
    }
}

/// One group of the look: its title with See all when it opens a page of all its items, its cards, and the lines on
/// the check and on a kept choice.
private struct LookGroup: View {
    let group: LookPickerModel.Group
    let pick: (LookPickerModel.Item) -> Void
    let openAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            SideBySide(.rowParts) {
                WholeWordsText(LookName.group(group.part))
                    .font(.groupLabel)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if group.opensAll {
                    PageLinkButton("look.seeAll", page: "look.all.title", action: openAll)
                        .accessibilityIdentifier("look.seeAll")
                }
            }
            LookCardStrip(chosen: group.chosen?.id, place: group.chosen?.place) {
                ForEach(group.items) { item in
                    LookCard(LookName.of(item), sample: item.cardSample, isChosen: item.isSelected) {
                        pick(item)
                    }
                    .id(item.id)
                    .accessibilityIdentifier("look.\(item.part).\(LookName.identifier(item))")
                }
            }
            LookGroupLines(group: group)
        }
        .accessibilityElement(children: .contain)
    }
}

/// The lines under the cards of a group: that more designs can join while they are checked, and what choosing another
/// does to a choice from an earlier version.
struct LookGroupLines: View {
    let group: LookPickerModel.Group

    var body: some View {
        if group.checksMore {
            WholeWordsText("look.designs.checking")
                .footerTextStyle()
                .accessibilityIdentifier("look.designs.checking")
        }
        if group.keepsAnEarlierLook {
            WholeWordsText("look.footer.kept")
                .footerTextStyle()
                .accessibilityIdentifier("look.footer.kept")
        }
    }
}

extension LookPickerModel.Item {
    /// What a card shows: a design its page, a palette its main colour, a font scheme the letters "Aa" in its face. The
    /// design's own palette shows its main colour beside its ground, and the design's own fonts their symbol. A choice
    /// with no sample, or one the CV keeps from an earlier version, is drawn by its part: a plain page, the letters in
    /// the system's face, or an empty circle.
    var cardSample: LookCardSample {
        switch kind {
        case .offered(let choice): Self.drawn(choice.sample, part: part, isTheDesignsOwn: false)
        case .designsOwn(let sample): Self.drawn(sample, part: part, isTheDesignsOwn: true)
        case .kept: Self.plain(part)
        }
    }

    private static func drawn(_ sample: LookChoice.Sample, part: LookPart, isTheDesignsOwn: Bool) -> LookCardSample {
        switch sample {
        case .none: plain(part)
        case .page(let png): .page(PagePicture.image(png: png))
        case .colors(let primary, let background):
            .colours(isTheDesignsOwn ? [colour(primary), colour(background)] : [colour(primary)])
        case .typeface(let typeface): isTheDesignsOwn ? .symbol(Symbol.designsFonts) : .letters(face(typeface))
        }
    }

    private static func plain(_ part: LookPart) -> LookCardSample {
        switch part {
        case .design: .page(nil)
        case .palette: .colours([])
        case .fonts: .letters(.system)
        }
    }

    private static func colour(_ rgb: LookChoice.RGB) -> SampleColour {
        SampleColour(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    private static func face(_ typeface: LookChoice.Typeface) -> SampleTypeface {
        switch typeface {
        case .system: .system
        case .serif: .serif
        case .rounded: .rounded
        case .avenir: .avenir
        }
    }
}
