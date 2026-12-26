import PrestoCVPresentation
import SwiftUI

/// The review of an import, over the editor (#404): the values to check, one row each in the order the import gave
/// them, which a tap leads to the field of (#700), then the text not imported, whole and selectable, with Copy. A part
/// with nothing in it is not drawn. Done, or a swipe down, closes it; the shell keeps it open after the editor stored,
/// so that the text to copy is never taken from under the person. On a wide screen it opens as a roomy page.
struct ImportReviewSheet: View {
    let review: ImportReviewViewModel
    /// Whether the screen under the sheet is narrow: on an iPad the sheet's own width class may be compact
    let isNarrow: Bool

    var body: some View {
        NavigationStack {
            List {
                if review.hasEntries {
                    checkSection
                }
                if review.hasNotImported {
                    notImportedSection
                }
            }
            .sheetTitleBar(
                Text("import.review.title"), button: .done, words: "import.done", actionIdentifier: "import.review.done"
            ) {
                review.closeSheet()
            }
        }
        // A medium sheet at an accessibility size shows one row
        .roomySheetDetents(isNarrow: isNarrow)
        // Each copy is told, the second too: the count changes with every tap, and is nil until the first
        .announce(review.didCopy ? review.copyCount : nil, words: { _ in "import.review.copied.announcement" })
    }

    private var checkSection: some View {
        Section {
            // The entries may repeat and never change, so their place tells them apart
            ForEach(Array(review.entries.enumerated()), id: \.offset) { offset, entry in
                ReviewRow(entry.field.label, value: entry.text, reason: entry.reason.words) {
                    review.choose(entry)
                }
                .accessibilityHint(Text("import.review.entry.hint"))
                .accessibilityIdentifier("import.review.entry.\(offset + 1)")
            }
        } header: {
            WholeWordsText("import.review.checkTitle")
                .accessibilityAddTraits(.isHeader)
        } footer: {
            Text("import.review.footer.tap")
                .footerTextStyle()
                .accessibilityIdentifier("import.review.footer.tap")
        }
    }

    private var notImportedSection: some View {
        Section {
            // The person may select a part and copy it with the system's menu; the pill copies the whole
            SideBySide(.textAndButton) {
                Text(verbatim: review.notImported)
                    .font(.bodyText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("import.review.notImported")
                CopyPill("import.review.copy", copied: "import.review.copied", isCopied: review.didCopy) {
                    copyPersonalTextToPasteboard(review.notImported)
                    review.noteCopied()
                }
                .accessibilityIdentifier("import.review.copy")
            }
        } header: {
            WholeWordsText("import.review.notImportedTitle")
                .accessibilityAddTraits(.isHeader)
        } footer: {
            Text("import.review.notImportedFooter")
                .footerTextStyle()
                .accessibilityIdentifier("import.review.footer")
        }
    }
}

/// Shows the review's sheet over the editor. A tap on a value closes the sheet, and its field is asked for once the
/// sheet is gone, since a field under a sheet cannot take the focus.
struct ReviewSheet: ViewModifier {
    let shell: ShellNavigationModel
    let review: Binding<ImportReviewViewModel?>
    @State private var isNarrow = true

    func body(content: Content) -> some View {
        content
            .onNarrowScreen { isNarrow = $0 }
            .sheet(item: review, onDismiss: { shell.reviewSheetWent() }) { review in
                ImportReviewSheet(review: review, isNarrow: isNarrow)
            }
    }
}
