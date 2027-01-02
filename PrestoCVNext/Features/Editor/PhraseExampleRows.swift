import PrestoCVPresentation
import SwiftUI

/// Some example phrases of one place (#1070): a tap copies one, and the row after them shows the rest.
struct PhraseExampleRows: View {
    let examples: PhraseExamplesViewModel
    let place: PhraseExamplesViewModel.Place
    /// Whether a line stands between two of them: in a form each is a row, which the form parts by itself.
    var drawsLines = false

    var body: some View {
        if let list = examples.list(in: place) {
            ForEach(list.rows) { row in
                CopyRow(
                    verbatim: row.text, copy: "import.review.copy", copied: row.field.copied, isCopied: row.isCopied,
                    hint: "readyLines.examples.hint", actionIdentifier: "readyLines.example"
                ) { examples.copy(row.id) }
                if drawsLines, list.more > 0 || row.id != list.rows.last?.id {
                    Divider()
                }
            }
            if list.more > 0 {
                MoreRow("readyLines.more \(list.more)") { examples.showAll(in: place) }
                    .accessibilityIdentifier("readyLines.examples.more")
            }
        }
    }
}

/// The example phrases of a job, under its description: a section of their own on the job's page; in the form, where
/// the fields of every job show in place, rows that open and close. Nothing at all where the trade has no phrase.
struct JobExamples: View {
    let examples: PhraseExamplesViewModel
    let job: RowID
    let onPage: Bool

    private var place: PhraseExamplesViewModel.Place { .job(job) }

    var body: some View {
        if examples.list(in: place) != nil {
            if onPage {
                Section {
                    PhraseExampleRows(examples: examples, place: place)
                } header: {
                    Text("readyLines.examples.title")
                } footer: {
                    Text("readyLines.examples.footer.job")
                }
            } else {
                DisclosureRow(
                    "readyLines.examples.title", identifier: "readyLines.examples.title", isExpanded: isOpen
                ) {
                    // One under the other, each as tall as its words: the row also holds the field of the description
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        PhraseExampleRows(examples: examples, place: place, drawsLines: true)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .onAppear { examples.jobAppeared(job) }
            }
        }
    }

    private var isOpen: Binding<Bool> {
        Binding {
            examples.areOpen(for: job)
        } set: { open in
            examples.setOpen(open, for: job)
        }
    }
}

extension View {
    /// Says each copy of an example phrase, to the hand and to VoiceOver, wherever in the editor the phrase is.
    func tellsCopies(of examples: PhraseExamplesViewModel?) -> some View {
        haptic(.success, trigger: examples?.lastCopy)
            .announce(examples?.lastCopy) { $0.field.announcement }
    }
}

private extension ExampleRow.Field {
    /// The small line of the phrase copied: the field it is for.
    var copied: LocalizedStringResource {
        switch self {
        case .profile: "readyLines.examples.copied.profile"
        case .description: "readyLines.examples.copied.description"
        }
    }

    /// What VoiceOver says once it is copied.
    var announcement: LocalizedStringResource {
        switch self {
        case .profile: "readyLines.examples.announcement.profile"
        case .description: "readyLines.examples.announcement.description"
        }
    }
}
