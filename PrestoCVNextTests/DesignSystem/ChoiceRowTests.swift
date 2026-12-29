import SwiftUI
import Testing
@testable import PrestoCV

/// The tiles of the ways to start (`ChoiceRow`), as the app resolves their colours in light and in dark (#695): the
/// white symbol reaches 3:1 on each, and each keeps one colour in both appearances, as the tiles of the system's
/// Settings do. `ContrastPairsTests` computes the same pairs from the colour sets on Linux; this test reads the tiles as
/// the app draws them, through the bundle's catalogue.
@MainActor
@Suite("ChoiceRow")
struct ChoiceRowTests {
    @Test("The white symbol reaches 3:1 on the tile of each way to start",
          arguments: [TileColour.accent, .iris, .azure, .orange, .grey], [ColorScheme.light, .dark])
    func symbolReads(colour: TileColour, scheme: ColorScheme) {
        let ratio = Self.contrast(Self.resolved(.tileSymbol, in: scheme), Self.resolved(colour.fill, in: scheme))

        #expect(ratio >= 3, "White on the tile `\(colour)` reaches \(ratio):1 in \(scheme)")
    }

    @Test(
        "The tile of a way to start keeps its colour in dark mode",
        arguments: [TileColour.accent, .iris, .azure, .orange, .grey])
    func tileKeepsItsColour(colour: TileColour) {
        let light = Self.hex(Self.resolved(colour.fill, in: .light))
        let dark = Self.hex(Self.resolved(colour.fill, in: .dark))

        #expect(light == dark, "The tile `\(colour)` is \(light) in light mode and \(dark) in dark mode")
    }

    #if os(iOS)
    @Test("A way to start is never under the smallest tap target",
          arguments: DynamicTypeSize.allCases)
    func rowIsATapTarget(_ textSize: DynamicTypeSize) throws {
        let row = ChoiceRow("start.blank", detail: "start.blank.detail", symbol: .newDocument, colour: .grey) {}
        let height = try laidOutSize(of: AnyView(row), at: textSize).height

        #expect(height >= TapTarget.minimumHeight, "`ChoiceRow` at `\(textSize)`: `\(height)` points tall")
    }

    @Test("A way to start grows with the text")
    func rowGrows() throws {
        let row = ChoiceRow("start.blank", detail: "start.blank.detail", symbol: .newDocument, colour: .grey) {}
        let usual = try laidOutSize(of: AnyView(row), at: .large).height
        let largest = try laidOutSize(of: AnyView(row), at: .accessibility5).height

        #expect(largest > usual * 1.5, "`ChoiceRow` is `\(usual)` points tall, and `\(largest)` at the largest text")
    }
    #endif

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
