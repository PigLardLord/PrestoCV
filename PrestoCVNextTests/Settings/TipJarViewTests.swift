#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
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
    private let pending = String(localized: "settings.tips.pending")
    private let purchaseFailed = String(localized: "settings.tips.purchaseFailed")

    /// The tip jar over the given answer of the store, open while `body` runs.
    private func open(
        answer: String, _ body: (ScreenInProcess, TipJarViewModel) async throws -> Void
    ) async throws {
        let tips = try await ScreenInProcess.composition(tips: answer).settings.makeTips()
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
            for sentence in [thanks, pending, purchaseFailed, retry] {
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
}
#endif
