import PrestoCVPresentation
import SwiftUI

/// The examples to start from, each with its title and the first lines of its summary, which tell two examples apart. A
/// footer says that the names and details in them are invented.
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
                        ExampleButton(title: example.title, summary: example.summary) { pick(example) }
                            .accessibilityIdentifier("examples.row")
                    }
                } footer: {
                    Text("examples.footer")
                        .footerTextStyle()
                        .accessibilityIdentifier("examples.footer")
                }
            }
            .navigationTitle(Text("examples.title"))
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("start.cancel") { dismiss() }
                        .accessibilityIdentifier("examples.cancel")
                }
            }
        }
    }
}

/// One example in the list: its title and summary are the example's own text, so they read as text, not as the accent
/// of a button (#633).
struct ExampleButton: View {
    let title: String
    let summary: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.small / 2) {
                Text(verbatim: title)
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                Text(verbatim: summary)
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
    }
}
