#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import PrestoCVWorkflowPorts
import SwiftUI
import Testing

/// The tip jar as the app makes it, over each answer the store can give. Its way in from Settings, and the thank-you
/// that leaves with the screen, are in `TipJarUITests`.
@MainActor
@Suite("The tip jar shows what the store answers")
struct TipJarViewTests {
    private let sizes = [
        String(localized: "settings.tips.small"), String(localized: "settings.tips.medium"),
        String(localized: "settings.tips.large"),
    ]
    private let intro = String(localized: "settings.tips.intro")
    private let retry = String(localized: "settings.tips.retry")
    private let thanks = String(localized: "settings.tips.thanks.title")
    /// The title of the page after a tip
    private let thanksTitle = String(localized: "settings.tips.thanks.short")
    private let pending = String(localized: "settings.tips.pending")
    private let purchaseFailed = String(localized: "settings.tips.purchaseFailed")

    /// The tip jar over the given answer of the store, open while `body` runs.
    private func open(
        answer: String, _ body: (ScreenInProcess, TipJarViewModel) async throws -> Void
    ) async throws {
        try await open(ScreenInProcess.composition(tips: answer).settings.makeTips(), body)
    }

    /// The given tip jar, open while `body` runs.
    private func open(
        _ tips: TipJarViewModel, _ body: (ScreenInProcess, TipJarViewModel) async throws -> Void
    ) async throws {
        try await ScreenInProcess.show(NavigationStack { TipJarView(tips: tips) }) { screen in
            try await screen.wait(for: intro)
            try await body(screen, tips)
        }
    }

    /// Chooses the small tip and waits until the store has answered the purchase.
    private func buyTheSmallTip(_ screen: ScreenInProcess, _ tips: TipJarViewModel) async throws {
        try await screen.wait(for: sizes[0])
        try screen.tap(sizes[0])
        #expect(tips.attempt != .idle, "The tap starts a purchase")
        try await screen.wait("The store answers the purchase") { tips.attempt != .buying(.small) }
        try await screen.wait("The offers can be chosen again") { sizes.allSatisfy(screen.isEnabled) }
    }

    @Test("A device that may not pay says so, with no offer and no new try")
    func purchasesAreOff() async throws {
        try await open(answer: "notAllowed") { screen, _ in
            try await screen.wait(for: String(localized: "settings.tips.notAllowed"))
            #expect(!sizes.contains(where: screen.shows))
            #expect(!screen.shows(retry))
        }
    }

    @Test("A failure says what went wrong and offers a new try", arguments: [
        ("unreachable", String(localized: "settings.tips.unreachable")),
        ("noOffers", String(localized: "settings.tips.noOffers")),
        ("failed", String(localized: "settings.tips.failed")),
    ])
    func failureOffersANewTry(answer: String, message: String) async throws {
        try await open(answer: answer) { screen, _ in
            try await screen.wait(for: message)
            #expect(screen.isEnabled(retry))
            #expect(!sizes.contains(where: screen.shows))
        }
    }

    @Test("A cancelled purchase leaves the offers as they were, with nothing said")
    func cancelKeepsTheOffers() async throws {
        try await open(answer: "cancelled") { screen, tips in
            try await buyTheSmallTip(screen, tips)
            #expect(tips.attempt == .idle, "The cancelled purchase is over")
            for sentence in [thanks, thanksTitle, pending, purchaseFailed, retry] {
                #expect(!screen.shows(sentence), "\(sentence) is not said")
            }
        }
    }

    @Test("A purchase that waits for approval says so, and the offers stay")
    func waitingForApproval() async throws {
        try await open(answer: "pending") { screen, tips in
            try await buyTheSmallTip(screen, tips)
            try await screen.wait(for: pending)
            #expect(!screen.shows(thanks))
            #expect(!screen.shows(retry))
        }
    }

    @Test("A failed purchase says it did not go through, and the offers stay for another try")
    func failedPurchase() async throws {
        try await open(answer: "purchaseFailed") { screen, tips in
            try await buyTheSmallTip(screen, tips)
            try await screen.wait(for: purchaseFailed)
            #expect(!screen.shows(thanks))
            #expect(!screen.shows(retry))
        }
    }

    @Test("A tip that went through is thanked, and the offers stay")
    func thanked() async throws {
        try await open(answer: "offers") { screen, tips in
            try await buyTheSmallTip(screen, tips)
            #expect(tips.attempt == .thanked)
            try await screen.wait(for: thanks)
            #expect(screen.reads(thanksTitle), "The title over the offers thanks too")
            #expect(screen.reads(String(localized: "settings.tips.thanks.body")))
            for sentence in [pending, purchaseFailed, retry] {
                #expect(!screen.shows(sentence), "\(sentence) is not said")
            }
        }
    }

    @Test("A purchase that cannot reach the store says so, and the offers stay for another try")
    func purchaseOffline() async throws {
        let tips = TipJarViewModel(selling: OfflineAtThePurchase(), clock: ContinuousClock(), limit: .seconds(30))
        try await open(tips) { screen, tips in
            try await buyTheSmallTip(screen, tips)
            #expect(tips.attempt == .unreachable)
            try await screen.wait(for: String(localized: "settings.tips.unreachable"))
            for sentence in [thanks, pending, purchaseFailed, retry] {
                #expect(!screen.shows(sentence), "\(sentence) is not said")
            }
        }
    }
}

/// A store that answers with its offers and is out of reach when the person buys one.
private struct OfflineAtThePurchase: TipSelling {
    let canPay = true

    func offers() async throws(TipFailure) -> [TipOffer] {
        [
            TipOffer(size: .small, price: "€1"), TipOffer(size: .medium, price: "€3"),
            TipOffer(size: .large, price: "€5"),
        ]
    }

    func purchase(_ size: TipSize, in window: TipWindow) async throws(TipFailure) -> TipPurchase { throw .unreachable }
    @MainActor func watched(_ window: TipWindow) -> TipWindow { window }
}
#endif
