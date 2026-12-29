import SwiftUI
import Testing
@testable import PrestoCV

/// The colours the system draws white on, and the mark of the chosen design, as the app resolves them in light and in
/// dark (#704, #748). In dark mode the accent is a bright mint, and white on it reaches about 1.8:1: the fill of a
/// swipe action that does not remove is the deep teal in both modes, and so is the circle of the chosen design, with a
/// white tick. In light mode both look as they did before. `ContrastPairsTests` computes the same pairs from the colour
/// sets on Linux; this test reads the roles as the app draws them, through the bundle's catalogue.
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

    @Test(
        "The circle of the chosen design reaches 3:1 on the white page, and its white tick on the circle",
        arguments: [ColorScheme.light, .dark]
    )
    func chosenBadgeReads(scheme: ColorScheme) {
        let circle = Self.resolved(.filledControl, in: scheme)
        let onPage = Self.contrast(circle, Self.resolved(.paper, in: scheme))
        let tick = Self.contrast(Self.resolved(.tileSymbol, in: scheme), circle)

        #expect(onPage >= 3, "The circle reaches \(onPage):1 on the page in \(scheme)")
        #expect(tick >= 3, "The tick reaches \(tick):1 on the circle in \(scheme)")
    }

    /// The dark cases above pass in light mode too, so they mean something only if the scheme reaches the catalogue.
    /// The accent has a value of its own in dark mode: it resolves to another colour there, whatever that colour is.
    @Test("The accent resolves to another colour in dark mode, so the dark cases measure dark values")
    func darkModeReachesTheCatalogue() {
        let light = Self.hex(Self.resolved(Self.accent, in: .light))
        let dark = Self.hex(Self.resolved(Self.accent, in: .dark))

        #expect(dark != light, "The accent is \(dark) in dark mode and \(light) in light mode")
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
