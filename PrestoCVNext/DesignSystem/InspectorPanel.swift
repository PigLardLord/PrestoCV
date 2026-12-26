import SwiftUI

/// The column beside a page on a wide screen (#703), such as the CV's page beside its form: what it shows stands on the
/// grey of a grouped list, one block under the other, and scrolls on its own. It fades in as the page makes room, and
/// shows at once when the person asked for less motion. A screen puts it beside its page with
/// `inspectorPanel(isShown:roomChanged:panel:)`.
struct InspectorPanel<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.medium) {
                content
            }
            .screenColumn(.content)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.groupedBackground)
    }
}

extension View {
    /// Shows `panel` in an `InspectorPanel` at the trailing side of the page while `isShown`. `roomChanged` hears
    /// whether the page has room for it, when the page shows and whenever its size changes. The keyboard takes no room
    /// here: an iPad held upright would else read as wider than tall. It goes around a split view, never around a
    /// stack, whose bar would end at the column.
    ///
    /// A plain column, not the system's inspector: around a split view in a narrow window the inspector took the Done
    /// button from the keyboard, even while it was not shown.
    func inspectorPanel(
        isShown: Bool, roomChanged: @escaping (Bool) -> Void, @ViewBuilder panel: () -> some View
    ) -> some View {
        HStack(spacing: 0) {
            self
            if isShown {
                Divider()
                    .ignoresSafeArea()
                InspectorPanel(content: panel)
                    .frame(width: InspectorColumn.width)
            }
        }
        .motion(.quick, value: isShown)
        .background {
            GeometryReader { room in
                Spacer()
                    .onChange(of: InspectorColumn.fits(in: room.size), initial: true) { _, fits in roomChanged(fits) }
            }
            .ignoresSafeArea(.keyboard)
        }
    }
}
