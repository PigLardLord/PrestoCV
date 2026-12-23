import SwiftUI
import PrestoCVPresentation

/// The language of the PDF's headings, and the way to change it (#407, #699), in a card of its own: a globe on a tile,
/// "Headings language", and a menu that shows the language in use and lists the languages the sheet offers. The choice
/// goes to the sheet, which keeps it in the CV, and VoiceOver tells the sentence "Headings in …" for each pick. A line
/// under them says the person's text is not translated. Until the sheet has read the CV, the same card stands unseen
/// with the first language offered, so that what stands below does not move when it appears.
struct HeadingsLanguageLine: View {
    let sheet: ExportSheetViewModel
    @Environment(\.locale) private var locale

    var body: some View {
        content
            .announce(sheet.languageToAnnounce) { chosen in
                let name = LanguageName.inSentence(chosen.language.tag, in: locale)
                return "export.headings \(name)"
            }
    }

    @ViewBuilder
    private var content: some View {
        if let language = sheet.effectiveLanguage {
            card(language)
        } else if let first = sheet.offeredLanguages.first {
            card(first)
                .hidden()
                .accessibilityHidden(true)
        }
    }

    /// The card: the tile and the name with the menu beside them, or under them at the accessibility sizes, then the
    /// line on the person's text
    private func card(_ language: ExportLanguage) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            SideBySide(.rowParts) {
                SymbolTile(.language, colour: TileColour.azure, size: .row)
                WholeWordsText("export.headings.menu")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("export.headings")
                change(language)
            }
            WholeWordsText("export.headings.notTranslated")
                .footerTextStyle()
                .accessibilityIdentifier("export.headings.notTranslated")
        }
        .card()
    }

    /// The menu of the offered languages, which shows the one in use. VoiceOver reads it once, as what it changes,
    /// with the language in use as its value: the menu's name is the words VoiceOver reads, and its label stays hidden,
    /// as the card's name stands beside it. Picking one hands it to the sheet, which keeps it as the CV's language.
    private func change(_ language: ExportLanguage) -> some View {
        ValueMenu(
            "export.headings.change.label", selection: Binding(get: { language }, set: { sheet.select(language: $0) }),
            form: .valueAlone
        ) {
            ForEach(sheet.offeredLanguages, id: \.self) { offered in
                Text(verbatim: LanguageName.alone(offered.tag, in: locale)).tag(offered)
            }
        }
        .accessibilityHint(Text("export.headings.change.hint"))
        .accessibilityInputLabels([Text("export.headings.change"), Text("export.headings.change.label")])
        .accessibilityIdentifier("export.headings.change")
    }
}
