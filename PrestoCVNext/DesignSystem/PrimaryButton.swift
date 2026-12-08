import SwiftUI

/// The main action of a screen, as wide as its column: the preferred look of `ActionButton`, Apple's large filled button.
struct PrimaryButton: View {
    private let title: LocalizedStringResource
    private let action: () -> Void

    init(_ title: LocalizedStringResource, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        ActionButton(emphasis: .preferred, action: action) {
            WholeWordsText(title)
                .frame(maxWidth: .infinity)
        }
    }
}
