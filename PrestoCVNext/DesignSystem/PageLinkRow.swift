import SwiftUI

/// A row that opens a fixed page of the app inside the same stack, such as the licences from the settings: its words
/// after a coloured symbol tile, and the chevron the system draws for a link. The caller gives the words, as a key of
/// the catalogue, the symbol and the colour of its tile, and the page.
/// The hint and the identifier stay with the caller.
///
/// Its form with two lines shows a `ListRow` as its words: a title over a line of detail, given as written, with a
/// leading piece in front, such as a notice and its licence among the licences (#702). VoiceOver reads it as one
/// button, the title first.
///
/// The row sets no height of its own: the system's list gives a link its row, as it does for a `NavigationLink`
/// that a screen writes.
///
/// It is not `PageRow`, which opens the page of one entry of the CV by an action and shows the person's own text, and
/// it is not `LinkRow`, which leaves the app.
struct PageLinkRow<Page: View>: View {
    private let words: PageLinkWords
    private let page: Page

    init(_ words: LocalizedStringKey, symbol: Symbol, colour: TileColour, @ViewBuilder page: () -> Page) {
        self.words = .tiled(words, symbol, colour)
        self.page = page()
    }

    init(verbatim title: String, detail: String, leading: ListRowLeading, @ViewBuilder page: () -> Page) {
        words = .row(title: title, detail: detail, leading: leading)
        self.page = page()
    }

    var body: some View {
        NavigationLink {
            page
        } label: {
            switch words {
            case .tiled(let key, let symbol, let colour): TiledWords(key, symbol: symbol, colour: colour)
            case .row(let title, let detail, let leading):
                ListRow(title, detail: detail, note: nil, status: nil, leading: leading)
            }
        }
    }
}

/// The words of a `PageLinkRow`: a key of the catalogue after a symbol tile, or a title over a line of detail with
/// a piece in front.
private enum PageLinkWords {
    case tiled(LocalizedStringKey, Symbol, TileColour)
    case row(title: String, detail: String, leading: ListRowLeading)
}
