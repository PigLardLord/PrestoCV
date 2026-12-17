import SwiftUI

/// A row that opens a fixed page of the app inside the same stack, such as the licences from the settings: its words,
/// and the chevron the system draws for a link. The caller gives the words, as a key of the catalogue, and the page.
/// The hint and the identifier stay with the caller.
///
/// The row sets no height of its own: the system's list gives a link its row, as it does for a `NavigationLink`
/// that a screen writes.
///
/// It is not `PageRow`, which opens the page of one entry of the CV by an action and shows the person's own text, and
/// it is not `LinkRow`, which leaves the app.
struct PageLinkRow<Page: View>: View {
    private let words: LocalizedStringKey
    private let page: Page

    init(_ words: LocalizedStringKey, @ViewBuilder page: () -> Page) {
        self.words = words
        self.page = page()
    }

    var body: some View {
        NavigationLink {
            page
        } label: {
            Text(words)
        }
    }
}
