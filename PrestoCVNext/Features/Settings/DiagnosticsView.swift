import PrestoCVPresentation
import SwiftUI

/// The Diagnostics screen of a test build: what the app recorded of the AI drafts and the imports on this device, the
/// summary of the chosen run, and the files of that run to share. The notice about what the summary holds is always at the
/// top. It reads the runs when it opens and drops the copies it made to share when it closes.
struct DiagnosticsView: View {
    let diagnostics: DiagnosticsViewModel

    var body: some View {
        content
            .navigationTitle(Text("diagnostics.title"))
            .inlineNavigationTitle()
            .toolbar {
                if !diagnostics.shareFiles.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(items: diagnostics.shareFiles) {
                            Label("diagnostics.share", symbol: .share)
                        }
                        .accessibilityIdentifier("diagnostics.share")
                    }
                }
            }
            .task { await diagnostics.load() }
            .onDisappear { Task { await diagnostics.finish() } }
    }

    @ViewBuilder
    private var content: some View {
        switch diagnostics.state {
        case .loading:
            LoadingView("diagnostics.loading")
        case .empty:
            Form {
                notice
                Section {
                    Text("diagnostics.empty")
                        .accessibilityIdentifier("diagnostics.empty")
                }
            }
            .formStyle(.grouped)
        case .listed:
            listed
        }
    }

    private var notice: some View {
        Section {
            InlineNotice(tone: diagnostics.state.noticeTone?.look, actions: []) {
                WholeWordsText("diagnostics.notice")
            }
        }
    }

    private var listed: some View {
        Form {
            notice
            Section {
                ForEach(diagnostics.rows) { row in
                    RunRow(row: row, isSelected: row.id == diagnostics.selection) {
                        Task { await diagnostics.select(row.id) }
                    }
                }
            }
            Section {
                Text(verbatim: diagnostics.summary)
                    .font(.code)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("diagnostics.summary")
                if diagnostics.copiesFailed {
                    Text("diagnostics.share.failed")
                        .font(.note)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("diagnostics.share.failed")
                }
            } header: {
                Text("diagnostics.summary.title")
            }
        }
        .formStyle(.grouped)
        .announce(diagnostics.selection, words: { _ in "diagnostics.summary.announcement" })
    }
}

/// One run: a tile of its kind, what it was, then when it began and how it ended. The chosen run has a check mark and
/// the selected trait.
private struct RunRow: View {
    let row: DiagnosticsRow
    let isSelected: Bool
    let choose: () -> Void

    var body: some View {
        TickRow(isSelected: isSelected, action: choose) {
            ListRow(
                String(localized: row.kind.words), detail: row.started.formatted(date: .abbreviated, time: .shortened),
                note: row.outcome.words, status: nil, leading: .tile(row.kind.symbol, TileColour.azure)
            )
        }
        .accessibilityIdentifier("diagnostics.run")
    }
}

extension DiagnosticsRow.Kind {
    /// What the run was
    var words: LocalizedStringResource {
        switch self {
        case .aiDraft: "diagnostics.run.draft"
        case .textImport: "diagnostics.run.import"
        }
    }

    /// The symbol on the tile of the run: a new CV for an AI draft, a CV brought in for an import
    var symbol: Symbol {
        switch self {
        case .aiDraft: Symbol.newDocument
        case .textImport: Symbol.importCV
        }
    }
}

extension DiagnosticsRow.Outcome {
    /// How the run ended
    var words: LocalizedStringResource {
        switch self {
        case .finished: "diagnostics.run.outcome.finished"
        case .failed: "diagnostics.run.outcome.failed"
        case .cancelled: "diagnostics.run.outcome.cancelled"
        case .unfinished: "diagnostics.run.outcome.unfinished"
        }
    }
}
