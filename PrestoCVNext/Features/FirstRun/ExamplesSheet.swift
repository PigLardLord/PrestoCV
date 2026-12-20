import PrestoCVPresentation
import SwiftUI

/// The examples to start from, each with its title and the first sentence of its summary, which tells two examples
/// apart. A footer says that the names and details in them are invented.
struct ExamplesSheet: View {
    let examples: [ExampleChoice]
    /// The person picked an example; the presenter closes the sheet.
    let pick: (ExampleChoice) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(examples, id: \.self) { example in
                        ExampleButton(title: example.title, lead: example.lead) { pick(example) }
                            .accessibilityIdentifier("examples.row")
                    }
                } footer: {
                    Text("examples.footer")
                        .footerTextStyle()
                        .accessibilityIdentifier("examples.footer")
                }
            }
            .sheetTitleBar(
                Text("examples.title"), button: .cancel, words: "start.cancel", actionIdentifier: "examples.cancel"
            ) {
                dismiss()
            }
        }
    }
}

/// One example in the list: its title, and the first sentence of its summary (`ExampleChoice.lead`), which tells two
/// examples apart. They are the example's own text, so they read as text, not as the accent of a button (#633).
struct ExampleButton: View {
    let title: String
    let lead: String
    let action: () -> Void

    var body: some View {
        ActionRow(action: action) {
            ListRow(title, detail: lead, note: nil, status: nil)
        }
        .foregroundStyle(Color.primary)
    }
}
