#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit

/// The two buttons on the card of a CV, in the list of the app: a list lays a button out differently than a page does.
/// Export PDF and Duplicate stand on the card of the latest CV, Edit and Export PDF on that of the only one.
@MainActor
@Suite("The card of a CV: its two buttons keep one look, side by side or one under the other", .keyboardToItself,
       .enabled("The list of an iPad has rows and no card") { await ListDevice.current == .phone })
struct CVCardButtonsTests {
    /// An iPhone, and the narrowest one, or one with its display zoomed
    private nonisolated static let screens: [CGFloat] = [375, 320]
    private nonisolated static let languages = ["de", "fr", "es"]

    /// The two buttons of a card, as they stand in the window
    private struct Buttons {
        let first: CGRect
        let second: CGRect
        let firstShowsSymbol: Bool
        let secondShowsSymbol: Bool

        var areSideBySide: Bool { first.minY == second.minY && first.maxX < second.minX }
        var areStacked: Bool { first.minX == second.minX && first.maxY < second.minY }
    }

    @Test("At the largest regular size a title with no room on its line sends both buttons to the width of the card",
          arguments: languages, screens)
    func stackedAtTheLargestRegularSize(language: String, screen: CGFloat) async throws {
        try await eachCard(in: language, on: screen, at: .extraExtraExtraLarge) { buttons, card in
            #expect(buttons.areStacked, "\(card): \(buttons)")
            let width = screen - 4 * Spacing.medium
            #expect(abs(buttons.first.width - width) < 1, "\(card): \(buttons)")
            #expect(abs(buttons.second.width - width) < 1, "\(card): \(buttons)")
        }
    }

    @Test("At the largest regular size both buttons keep their symbol", arguments: languages, screens)
    func symbolsGoTogether(language: String, screen: CGFloat) async throws {
        try await eachCard(in: language, on: screen, at: .extraExtraExtraLarge) { buttons, card in
            #expect(buttons.firstShowsSymbol, "\(card): \(buttons)")
            #expect(buttons.secondShowsSymbol, "\(card): \(buttons)")
        }
    }

    @Test("At the default size the buttons stand side by side, half the card each, no taller than a tap target",
          arguments: languages, screens)
    func sideBySideAtTheDefaultSize(language: String, screen: CGFloat) async throws {
        try await eachCard(in: language, on: screen, at: .large) { buttons, card in
            #expect(buttons.areSideBySide, "\(card): \(buttons)")
            let half = (screen - 4 * Spacing.medium - Spacing.small) / 2
            #expect(abs(buttons.first.width - half) < 1, "\(card): \(buttons)")
            #expect(abs(buttons.second.width - half) < 1, "\(card): \(buttons)")
            #expect(buttons.first.height == TapTarget.minimumHeight, "\(card): \(buttons)")
            #expect(buttons.second.height == TapTarget.minimumHeight, "\(card): \(buttons)")
        }
    }

    // MARK: Reading the card

    /// Checks the card of the only CV, then that of the latest of two.
    private func eachCard(
        in language: String, on screen: CGFloat, at textSize: UIContentSizeCategory,
        _ check: (Buttons, String) throws -> Void
    ) async throws {
        let locale = Locale(identifier: language)
        func label(_ key: String.LocalizationValue) -> String {
            String(localized: LocalizedStringResource(key, locale: locale))
        }
        let export = label("list.action.export.label \("Site Foreman")")
        let edit = label("list.action.edit.label \("Site Foreman")")
        let duplicate = label("list.action.duplicate.label \("Site Foreman")")
        let shape = ScreenShape(width: screen, height: 1500, textSize: textSize)
        for (cvs, first, second) in [([SeededCV.foreman], edit, export), ([.foreman, .surveyor], export, duplicate)] {
            try await ShellInProcess.show(cvs, in: shape, locale: locale) { app in
                try await app.screen.wait(for: first)
                try await app.screen.wait(for: second)
                let frames = (app.screen.frame(of: first), app.screen.frame(of: second))
                let pixels = try Pixels(of: app.screen.window)
                let buttons = Buttons(
                    first: frames.0, second: frames.1,
                    firstShowsSymbol: Self.showsSymbol(in: frames.0, of: pixels),
                    secondShowsSymbol: Self.showsSymbol(in: frames.1, of: pixels))
                try check(buttons, "\(first) and \(second) on \(screen) points")
            }
        }
    }

    /// Whether the ink in a button starts with a symbol: a shape no wider than a tall letter is high, then a gap wider
    /// than the one between two letters. The first word of every title is wider than that.
    private static func showsSymbol(in button: CGRect, of pixels: Pixels) -> Bool {
        let rows = Int(button.minY.rounded(.up))..<Int(button.maxY.rounded(.down))
        let columns = Int(button.minX.rounded(.up))..<Int(button.maxX.rounded(.down))
        let inked = columns.filter { x in rows.contains { y in pixels.lightness(x: x, y: y) < 0.5 } }
        guard let start = inked.first else { return false }
        let gapBetweenLetters = 4
        guard let end = zip(inked, inked.dropFirst()).first(where: { $1 - $0 > gapBetweenLetters })?.0 else {
            return false
        }
        let widestSymbol = 32
        return end - start < widestSymbol
    }
}
#endif
