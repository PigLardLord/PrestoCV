import PrestoCVPresentation
import SwiftUI

/// The search of the person's trade, which a new chat of the coach starts from, and a chat whose trade is changed goes
/// back to (#718): a field with the keyboard up, the common trades until something is typed, then the trades found. The
/// last row goes on without a trade of the list, whatever the search shows. When another trade would leave answers out
/// of the CV, a notice over the trades says so before it is taken. The view model searches and decides what to offer.
struct TradeSearchView: View {
    @Bindable var search: TradeSearchViewModel
    /// The notice of the answers the trade tapped would leave out, nil while there is none.
    let leavesOut: AnswersLeftOutNotice?
    /// Which notice it is: another trade can leave out as many.
    let warning: Int?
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
                Section {
                    PageRow(
                        title: String(localized: "coach.trades.notListed"),
                        line: String(localized: "coach.trades.notListed.detail"), level: nil
                    ) {
                        search.goOnWithoutATrade()
                    }
                    .accessibilityIdentifier("coach.trades.notListed")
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
                ownWords
            } header: {
                SectionHeader("coach.trades.none")
            } footer: {
                Text("coach.trades.none.hint")
                    .footerTextStyle()
            }
        }
    }

    private var rows: some View {
        ForEach(search.rows) { row in
            PageRow(
                title: row.name, line: row.otherName.map { name in String(localized: "coach.trades.also \(name)") },
                level: nil
            ) {
                search.pick(row)
            }
            .accessibilityIdentifier("coach.trades.trade")
        }
    }

    /// "Continua con «…»": the questions start with what the person typed as their trade.
    @ViewBuilder
    private var ownWords: some View {
        if let words = search.ownWords {
            PageRow(
                title: String(localized: "coach.trades.goOn \(words)"),
                line: String(localized: "coach.trades.goOn.detail"), level: nil
            ) {
                search.goOnWithOwnWords()
            }
            .accessibilityIdentifier("coach.trades.goOn")
        }
    }
}
