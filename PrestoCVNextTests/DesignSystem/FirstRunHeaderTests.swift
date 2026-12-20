import SwiftUI
import Testing
@testable import PrestoCV

/// The welcome of the first run (`FirstRunHeader`, #695): its ground is the brand's deep green, a value of its own in
/// each appearance, and its white words reach 4.5:1 on it in both.
@MainActor
@Suite("FirstRunHeader")
struct FirstRunHeaderTests {
    @Test("White words reach 4.5:1 on the brand's green", arguments: [ColorScheme.light, .dark])
    func wordsRead(scheme: ColorScheme) {
        let ratio = Self.contrast(Self.resolved(.tileSymbol, in: scheme), Self.resolved(.brand, in: scheme))

        #expect(ratio >= 4.5, "White on the brand's green reaches \(ratio):1 in \(scheme)")
    }

    @Test("The brand's green is deeper in dark mode, so the dark case measures a dark value")
    func darkModeHasItsOwnGreen() {
        let light = Self.hex(Self.resolved(.brand, in: .light))
        let dark = Self.hex(Self.resolved(.brand, in: .dark))

        #expect(light == "#0E3B34", "The brand's green is \(light) in light mode")
        #expect(dark == "#0A2925", "The brand's green is \(dark) in dark mode")
    }

    // MARK: - Resolving and measuring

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
