import PrestoCVPresentation
import SwiftUI

/// The review of an import, over the editor (#404): the values to check, one row each in the order the import gave
/// them, then the text not imported, whole and selectable, with Copy all. A part with nothing in it is not drawn. Done,
/// or a swipe down, closes it; the shell keeps it open after the editor stored, so that the text to copy is never taken
/// from under the person.
struct ImportReviewSheet: View {
    let review: ImportReviewViewModel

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
        .sheetDetents()
        .presentationSizing(.form)
        // Each copy is told, the second too: the count changes with every tap, and is nil until the first
        .announce(review.didCopy ? review.copyCount : nil, words: { _ in "import.review.copied.announcement" })
    }

    private var checkSection: some View {
        Section {
            // The entries may repeat and never change, so their place tells them apart
            ForEach(Array(review.entries.enumerated()), id: \.offset) { offset, entry in
                entryRow(entry)
                    .accessibilityIdentifier("import.review.entry.\(offset + 1)")
            }
        } header: {
            WholeWordsText("import.review.checkTitle")
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// Where the value is, the person's text, and why to check it: one element for VoiceOver, read in that order. The
    /// words say what each line is, so no colour tells it.
    private func entryRow(_ entry: ReviewEntry) -> some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            WholeWordsText(entry.field.label)
                .font(.noteStrong)
                .foregroundStyle(.secondary)
            WholeWordsText(verbatim: entry.text)
                .font(.bodyText)
                .foregroundStyle(.primary)
            WholeWordsText(entry.reason.words)
                .font(.note)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var notImportedSection: some View {
        Section {
            // The person may select a part and copy it with the system's menu, hence "Copy all" below
            Text(verbatim: review.notImported)
                .font(.bodyText)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("import.review.notImported")
            ActionRow {
                copyToPasteboard(review.notImported)
                review.noteCopied()
            } label: {
                if review.didCopy {
                    Label("import.review.copied", symbol: .copied)
                } else {
                    Label("import.review.copy", symbol: .copy)
                }
            }
            .accessibilityIdentifier("import.review.copy")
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
