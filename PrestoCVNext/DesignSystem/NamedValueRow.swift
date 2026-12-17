import SwiftUI

/// A row that shows a name and its value, read as one element, such as the version of the app. The person can select
/// the value. It takes no tap: a row with a value that acts is an `ActionRow` with a `NameAndValue` as its label.
struct NamedValueRow: View {
    private let name: LocalizedStringKey
    private let value: String

    init(_ name: LocalizedStringKey, value: String) {
        self.name = name
        self.value = value
    }

    var body: some View {
        NameAndValue {
            Text(name)
        } value: {
            Text(verbatim: value)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }
}
