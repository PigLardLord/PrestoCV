import PrestoCVPresentation
import SwiftUI

/// The tip jar: what the store offers, or why it offers nothing. It reads the offers when it opens, and a failure that
/// can change offers a new try. A row shows a size and its price as the store writes it, and buys that tip through the
/// store's sheet; what became of the purchase shows above the offers until the screen closes. The heart over the page
/// beats while no purchase runs, and bounces once when the store confirms a tip.
struct TipJarView: View {
    let tips: TipJarViewModel
    @State private var anchor = TipWindowAnchor()

    var body: some View {
        content
            .tipWindow(anchor)
            .navigationTitle(Text("settings.tips.title"))
            .inlineNavigationTitle()
            .task { await tips.load() }
            .announce(tips.attempt, sentences: \.sentences, told: { _ in })
            .haptic(.success, trigger: tips.attempt) { _, new in new == .thanked }
    }

    @ViewBuilder
    private var content: some View {
        switch tips.state {
        case .loading:
            LoadingView("settings.tips.loading")
        case .offers(let rows):
            Form {
                introduction
                purchaseNotice
                Section {
                    ForEach(rows) { row in
                        TipRowView(row: row, isBuying: tips.attempt == .buying(row.size)) {
                            // The model reads the window at the tap, and only when the tap starts a purchase, so that the
                            // store's sheet opens in the window where the person tapped
                            tips.buy(row.size, in: { anchor.window })
                        }
                        .disabled(tips.attempt.isBuying)
                    }
                } footer: {
                    Text("settings.tips.footer")
                }
            }
            .formStyle(.grouped)
        case .unavailable(let reason):
            Form {
                introduction
                Section { notice(for: reason) }
            }
            .formStyle(.grouped)
        }
    }

    /// What became of the tip the person chose: nothing for a purchase running or cancelled.
    @ViewBuilder
    private var purchaseNotice: some View {
        switch tips.attempt {
        case .idle, .buying:
            EmptyView()
        case .thanked:
            Section {
                InlineNotice(tone: .done, actions: []) {
                    Label {
                        VStack(alignment: .leading, spacing: Spacing.small) {
                            WholeWordsText("settings.tips.thanks.title")
                                .font(.lead)
                            WholeWordsText("settings.tips.thanks.body")
                        }
                    } icon: {
                        Image(symbol: .done)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("settings.tips.thanks")
            }
        case .pending:
            purchaseNotice("settings.tips.pending")
                .accessibilityIdentifier("settings.tips.pending")
        case .failed:
            purchaseNotice("settings.tips.purchaseFailed")
                .accessibilityIdentifier("settings.tips.purchaseFailed")
        case .unreachable:
            purchaseNotice("settings.tips.unreachable")
                .accessibilityIdentifier("settings.tips.purchaseUnreachable")
        }
    }

    /// A notice with no button: the rows below are the new try.
    private func purchaseNotice(_ words: LocalizedStringResource) -> some View {
        Section {
            InlineNotice(tone: tips.attempt.noticeTone?.look, actions: []) {
                WholeWordsText(words)
            }
        }
    }

    private var isThanking: Bool { tips.attempt == .thanked }

    private var introduction: some View {
        Section {
            PageOpening {
                BeatingHeart(isThanking: isThanking, isCovered: tips.attempt.isBuying)
            } title: {
                Text(isThanking ? "settings.tips.thanks.short" : "settings.tips.title")
            } detail: {
                Text("settings.tips.intro")
                    .accessibilityIdentifier("settings.tips.intro")
            }
        }
    }

    @ViewBuilder
    private func notice(for reason: TipUnavailability) -> some View {
        switch reason {
        case .notAllowed:
            InlineNotice(tone: reason.tone.look, actions: []) {
                WholeWordsText("settings.tips.notAllowed")
            }
            .accessibilityIdentifier("settings.tips.notAllowed")
        case .unreachable:
            retryNotice(reason) { WholeWordsText("settings.tips.unreachable") }
        case .noOffers:
            retryNotice(reason) { WholeWordsText("settings.tips.noOffers") }
        case .failed:
            retryNotice(reason) { WholeWordsText("settings.tips.failed") }
        }
    }

    private func retryNotice(
        _ reason: TipUnavailability, @ViewBuilder _ message: () -> some View
    ) -> some View {
        InlineNotice(actionTitle: "settings.tips.retry", actionIdentifier: "settings.tips.retry", emphasis: .preferred,
                     tone: reason.tone.look, action: { Task { await tips.retry() } }, message: message)
    }
}

/// A size and its price, one button that buys that tip.
private struct TipRowView: View {
    let row: TipRow
    let isBuying: Bool
    let buy: () -> Void

    var body: some View {
        ActionRow(action: buy) {
            PricedWords(name, symbol: symbol, colour: colour, price: row.price, isBuying: isBuying)
        }
        .accessibilityValue(isBuying ? Text("settings.tips.row.buying") : Text(verbatim: ""))
        .accessibilityHint(Text("settings.tips.row.hint"))
        .accessibilityIdentifier("settings.tips.row.\(String(describing: row.size))")
    }

    private var name: LocalizedStringResource {
        switch row.size {
        case .small: "settings.tips.small"
        case .medium: "settings.tips.medium"
        case .large: "settings.tips.large"
        }
    }

    private var symbol: Symbol {
        switch row.size {
        case .small: .smallTip
        case .medium: .mediumTip
        case .large: .largeTip
        }
    }

    private var colour: TileColour {
        switch row.size {
        case .small: TileColour.orange
        case .medium: TileColour.violet
        case .large: TileColour.amber
        }
    }
}

extension TipAttempt {
    /// Whether a purchase runs, so that no row starts a second one.
    fileprivate var isBuying: Bool {
        if case .buying = self { true } else { false }
    }

    /// What VoiceOver says when the purchase ends: the notice's words. A purchase running or cancelled says nothing.
    fileprivate var sentences: [LocalizedStringResource] {
        switch self {
        case .idle, .buying: []
        case .thanked: ["settings.tips.thanks.title", "settings.tips.thanks.body"]
        case .pending: ["settings.tips.pending"]
        case .failed: ["settings.tips.purchaseFailed"]
        case .unreachable: ["settings.tips.unreachable"]
        }
    }
}
