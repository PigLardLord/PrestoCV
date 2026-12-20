import SwiftUI
import Testing
@testable import PrestoCV

/// The colours the system draws white on, and the ink on the accent, as the app resolves them in light and in dark
/// (#704). In dark mode the accent is a bright mint, and white on it reaches about 1.8:1: the fill of a swipe action
/// that does not remove is the deep teal in both modes, and the tick on the accent is a deep ink in dark mode. In light
/// mode both look as they did before. `ContrastPairsTests` computes the same pairs from the colour sets on Linux; this
/// test reads the roles as the app draws them, through the bundle's catalogue.
@MainActor
@Suite("ColourRole")
struct ColourRoleTests {
    @Test(
        "The system's white symbol reaches 3:1 on the fill of a swipe action that does not remove",
        arguments: [ColorScheme.light, .dark]
    )
    func swipeSymbolReads(scheme: ColorScheme) {
        let ratio = Self.contrast(Self.white, Self.resolved(.swipeFill, in: scheme))

        #expect(ratio >= 3, "White on the swipe fill reaches \(ratio):1 in \(scheme)")
    }

    @Test("In light mode a swipe action that does not remove keeps the accent's fill")
    func swipeFillInLightIsTheAccent() {
        let fill = Self.hex(Self.resolved(.swipeFill, in: .light))

        #expect(fill == Self.hex(Self.resolved(Self.accent, in: .light)), "The swipe fill is \(fill) in light mode")
    }

    @Test("The tick on the accent reaches 3:1", arguments: [ColorScheme.light, .dark])
    func tickReads(scheme: ColorScheme) {
        let ratio = Self.contrast(Self.resolved(.accentInk, in: scheme), Self.resolved(Self.accent, in: scheme))

        #expect(ratio >= 3, "The ink on the accent reaches \(ratio):1 in \(scheme)")
    }

    /// The dark cases above pass in light mode too, so they mean something only if the scheme reaches the catalogue.
    /// The accent has a value of its own in dark mode: it resolves to another colour there, whatever that colour is.
    @Test("The accent resolves to another colour in dark mode, so the dark cases measure dark values")
    func darkModeReachesTheCatalogue() {
        let light = Self.hex(Self.resolved(Self.accent, in: .light))
        let dark = Self.hex(Self.resolved(Self.accent, in: .dark))

        #expect(dark != light, "The accent is \(dark) in dark mode and \(light) in light mode")
    }

    @Test("In light mode the tick on the accent stays white")
    func tickInLightIsWhite() {
        let tick = Self.hex(Self.resolved(.accentInk, in: .light))

        #expect(tick == Self.hex(Self.white), "The tick is \(tick) in light mode")
    }

    // MARK: - Resolving and measuring

    /// The accent of the whole build, read from the catalogue as the system reads it for `.tint`
    private static let accent = Color(ColorResource(name: "AccentColor", bundle: .main))
    private static let white = Color.Resolved(red: 1, green: 1, blue: 1)

    private static func resolved(_ colour: Color, in scheme: ColorScheme) -> Color.Resolved {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        return colour.resolve(in: environment)
    }

    private static func hex(_ colour: Color.Resolved) -> String {
        let parts = [colour.red, colour.green, colour.blue].map { Int((Double($0) * 255).rounded()) }
        return "#" + parts.map { String($0, radix: 16, uppercase: true) }.map { $0.count == 1 ? "0" + $0 : $0 }.joined()
    }

    /// The contrast of WCAG 2: the relative luminance of each colour, from its linear components
    private static func contrast(_ first: Color.Resolved, _ second: Color.Resolved) -> Double {
        func luminance(_ colour: Color.Resolved) -> Double {
            0.2126 * Double(colour.linearRed) + 0.7152 * Double(colour.linearGreen) + 0.0722 * Double(colour.linearBlue)
        }
        let lighter = max(luminance(first), luminance(second))
        let darker = min(luminance(first), luminance(second))
        return (lighter + 0.05) / (darker + 0.05)
    }
}
