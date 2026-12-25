import SwiftUI

/// A row that opens and closes what is under it, such as the file a support mail carries. The row is at least a tap
/// target tall.
struct DisclosureRow<Content: View>: View {
    private let words: LocalizedStringKey
    private let identifier: String
    @Binding private var isExpanded: Bool
    private let content: Content

    init(
        _ words: LocalizedStringKey, identifier: String, isExpanded: Binding<Bool>, @ViewBuilder content: () -> Content
    ) {
        self.words = words
        self.identifier = identifier
        _isExpanded = isExpanded
        self.content = content()
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            content
        } label: {
            // On the label, not the group: the group's identifier would also name what is under it
            Text(words)
                .frame(minHeight: TapTarget.minimumHeight)
                .accessibilityIdentifier(identifier)
        }
    }
}
