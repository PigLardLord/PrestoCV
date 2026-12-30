import PrestoCVPresentation
import SwiftUI

/// The search of the person's trade, which a new chat of the coach starts from, and a chat whose trade is changed goes
/// back to (#718): a field with the keyboard up, the common trades until something is typed, then the trades found. The
/// last row goes on without a trade of the list, whatever the search shows. With questions in another language than the
/// CV's, what is typed is not offered as the trade (#968): that row then stands alone where nothing is found. When
/// another trade would leave answers out of the CV, a notice over the trades says so before it is taken. The view model
/// searches and decides what to offer.
struct TradeSearchView: View {
    @Bindable var search: TradeSearchViewModel
    /// The language of the CV, which the names of the trades are in.
    let cvLanguage: String
    /// The notice of the answers the trade tapped would leave out, nil while there is none.
    let leavesOut: CoachChangeNoticeView?
    /// Which notice it is: another trade can leave out as many.
    let warning: Int?
    @Environment(\.locale) private var locale
    @Environment(\.wordsLanguage) private var chatLanguage
    @FocusState private var focus: Field?
    @AccessibilityFocusState private var spoken: Field?

    private enum Field: Hashable {
        case search
    }

    private enum Place: Hashable {
        case leavesOut
    }

    var body: some View {
        ScrollViewReader { scroll in
            Form {
                if let leavesOut {
                    Section { leavesOut.id(Place.leavesOut) }
                }
                trades
                if !isNotListedAmongTheTrades {
                    Section { notListed }
                }
            }
            .formStyle(.grouped)
            .readableScrollContent()
            // The rows reach under the keyboard: a drag puts it away
            .scrollDismissesKeyboard(.immediately)
            // The best match is the first row, which a list scrolled before would hide
            .onChange(of: search.rows) { _, rows in
                if let first = rows.first { scroll.scrollTo(first.id) }
            }
            // The row tapped can be far down, and the keyboard would hide half of the notice
            .onChange(of: warning) { _, warning in
                guard warning != nil else { return }
                focus = nil
                scroll.scrollTo(Place.leavesOut, anchor: .top)
            }
        }
        .safeAreaBar(edge: .top) {
            SearchPill(
                "coach.trades.search", text: $search.query, clear: "coach.trades.search.clear",
                actionIdentifier: "coach.trades.search.clear", focus: FieldFocus(keyboard: $focus, voiceOver: $spoken),
                as: .search
            )
            .fieldInput(.plain)
            .submitLabel(.search)
            .padding(.horizontal, Spacing.medium)
            .padding(.bottom, Spacing.small)
            .readableWidth()
        }
        .onAppear { focus = .search }
        .announce(search.announcesNoMatch ? true : nil, sentences: { _ in ["coach.trades.none"] }) { _ in
            search.noMatchWasTold()
        }
    }

    @ViewBuilder
    private var trades: some View {
        switch search.state {
        case .reading:
            Section { RowText("coach.trades.reading") }
        case .nothingToSearch:
            if search.ownWords != nil {
                Section { ownWords }
            }
        case .common:
            if !search.rows.isEmpty {
                Section {
                    rows
                } header: {
                    SectionHeader("coach.trades.common")
                }
            }
        case .found:
            Section { rows }
        case .noMatch:
            Section {
                if isNotListedAmongTheTrades { notListed } else { ownWords }
            } header: {
                SectionHeader("coach.trades.none")
            } footer: {
                WholeWordsText("coach.trades.none.hint")
                    .footerTextStyle()
            }
        }
    }

    private var rows: some View {
        ForEach(search.rows) { row in
            PageRow(
                title: row.name, spokenLine: row.otherName.map(other), level: nil
            ) {
                search.pick(row)
            }
            .environment(\.wordsLanguage, cvLanguage)
            .accessibilityIdentifier("coach.trades.trade")
        }
    }

    /// "Detto anche: …": the words of the chat, with a name of the CV's language.
    private func other(_ name: String) -> Text {
        Text(verbatim: Self.also(name).words(in: locale), spokenIn: chatLanguage,
             naming: name, spokenIn: cvLanguage)
    }

    private static func also(_ name: String) -> LocalizedStringResource { "coach.trades.also \(name)" }
    private static func goOn(_ words: String) -> LocalizedStringResource { "coach.trades.goOn \(words)" }
    private static let notListedTitle: LocalizedStringResource = "coach.trades.notListed"
    private static let sameQuestions: LocalizedStringResource = "coach.trades.notListed.detail"

    /// Whether going on without a trade is the one way on from a search that found nothing.
    private var isNotListedAmongTheTrades: Bool { search.state == .noMatch && search.ownWords == nil }

    /// "Il mio mestiere non c'è": the questions start with no trade.
    private var notListed: some View {
        PageRow(title: Self.notListedTitle.words(in: locale), line: Self.sameQuestions.words(in: locale), level: nil) {
            search.goOnWithoutATrade()
        }
        .accessibilityIdentifier("coach.trades.notListed")
    }

    /// "Continua con «…»": the questions start with what the person typed as their trade.
    @ViewBuilder
    private var ownWords: some View {
        if let words = search.ownWords {
            PageRow(
                title: Self.goOn(words).words(in: locale), line: Self.sameQuestions.words(in: locale), level: nil
            ) {
                search.goOnWithOwnWords()
            }
            .accessibilityIdentifier("coach.trades.goOn")
        }
    }
}
