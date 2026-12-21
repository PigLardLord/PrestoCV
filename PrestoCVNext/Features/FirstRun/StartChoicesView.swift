import PrestoCVPresentation
import SwiftUI

/// The ways to start a CV, as the view model's entries give them, in their order: the import, then the scan where the
/// camera scans, the examples and blank. Each is a row of its kind, with its tile, its title and a line that says what
/// it does, and the rows stand in one card. The examples are one way here, which opens them in a sheet; the scan opens
/// the import with its camera. When the examples cannot be read, a line says why in their place. The first run shows
/// the ways under its welcome, "+" in the sidebar in a sheet of its own.
struct StartChoicesView: View {
    let firstRun: FirstRunViewModel
    /// Opens what the person chose, once the examples sheet has closed.
    let choose: (StartChoice) -> Void
    @State private var showingExamples = false
    /// The example picked in the sheet, opened when the sheet has closed.
    @State private var pickedExample: ExampleChoice?

    var body: some View {
        let entries = firstRun.entries
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                if index > 0 {
                    Divider()
                }
                if let kind = entry.row {
                    ChoiceRow(kind.title, detail: kind.detail, symbol: kind.symbol, colour: kind.tile) {
                        open(entry)
                    }
                    .accessibilityHint(kind.hint)
                    .accessibilityIdentifier(kind.identifier)
                } else if case .examplesIssue(let issue) = entry {
                    issueLine(issue)
                }
            }
        }
        .card()
        .sheet(isPresented: $showingExamples, onDismiss: openPickedExample) {
            ExamplesSheet(examples: Self.examples(in: entries)) { example in
                pickedExample = example
                showingExamples = false
            }
        }
    }

    private func issueLine(_ issue: ExamplesIssue) -> some View {
        WholeWordsText(issue == .unavailable ? "start.examples.unavailable" : "start.examples.failed")
            .footerTextStyle()
            .padding(.vertical, Spacing.small)
            .accessibilityIdentifier("start.examples.issue")
    }

    /// What a tap on the row of an entry opens: the examples open their sheet, every other way goes to the presenter.
    private func open(_ entry: StartEntry) {
        switch entry {
        case .importCV: choose(.importCV)
        case .scan: choose(.scan)
        case .examples: showingExamples = true
        case .examplesIssue: break
        case .blank: choose(.blank)
        }
    }

    private static func examples(in entries: [StartEntry]) -> [ExampleChoice] {
        for entry in entries {
            if case .examples(let examples) = entry { return examples }
        }
        return []
    }

    private func openPickedExample() {
        guard let pickedExample else { return }
        self.pickedExample = nil
        choose(.example(pickedExample))
    }
}

/// The look and the words of each kind of row: its symbol, the colour of its tile, its title and its line, and the
/// identifier UI tests find it by. The scan says in its hint that it opens the camera.
private extension StartRow {
    var symbol: Symbol {
        switch self {
        case .importCV: Symbol.importCV
        case .scan: Symbol.scan
        case .examples: Symbol.example
        case .blank: Symbol.newDocument
        }
    }

    var tile: TileColour {
        switch self {
        case .importCV: TileColour.accent
        case .scan: TileColour.azure
        case .examples: TileColour.orange
        case .blank: TileColour.grey
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .importCV: "start.import"
        case .scan: "start.scan"
        case .examples: "start.examples"
        case .blank: "start.blank"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .importCV: "start.import.detail"
        case .scan: "start.scan.detail"
        case .examples: "start.examples.detail"
        case .blank: "start.blank.detail"
        }
    }

    var hint: Text {
        switch self {
        case .scan: Text("start.scan.hint")
        case .importCV, .examples, .blank: Text(verbatim: "")
        }
    }

    var identifier: String {
        switch self {
        case .importCV: "start.import"
        case .scan: "start.scan"
        case .examples: "start.examples"
        case .blank: "start.blank"
        }
    }
}
