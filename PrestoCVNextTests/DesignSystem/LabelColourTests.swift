#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// The labels of the bordered buttons, the words of a row that removes and the price of a tip, as they are drawn in a
/// window of the test's own (#730): each reaches 4.5:1 on the fill or the row right around it, in light and in dark,
/// and a button that removes stays red. `ContrastPairsTests` computes the same pairs from the colour sets and from the
/// fills measured on pictures; this test reads what the system draws with them.
@MainActor
@Suite("LabelColour")
struct LabelColourTests {
    @Test("The label of a standard button reads on its fill", arguments: [UIUserInterfaceStyle.light, .dark])
    func standardLabel(style: UIUserInterfaceStyle) throws {
        let ratio = try Self.labelRatio(of: ActionButton("editor.action.saveAsCopy", emphasis: .standard) {}, in: style)

        #expect(ratio >= 4.5, "The label reaches \(ratio):1 in \(style.name)")
    }

    @Test(
        "The label of a button that removes is red and reads on its fill",
        arguments: [UIUserInterfaceStyle.light, .dark])
    func removalLabel(style: UIUserInterfaceStyle) throws {
        let button = ActionButton("editor.action.saveAsCopy", emphasis: .destructive) {}
        let ratio = try Self.labelRatio(of: button, in: style)
        let pixels = try Pixels(of: button, in: style)

        #expect(ratio >= 4.5, "The label reaches \(ratio):1 in \(style.name)")
        #expect(Self.red(in: pixels) > 50 && Self.otherThanRed(in: pixels) == 0, "not red in \(style.name)")
    }

    @Test(
        "The fill of a bordered button stays grey under its label",
        arguments: [ButtonEmphasis.standard, .destructive], [UIUserInterfaceStyle.light, .dark])
    func greyFill(emphasis: ButtonEmphasis, style: UIUserInterfaceStyle) throws {
        let button = ActionButton("editor.action.saveAsCopy", emphasis: emphasis) {}
        let fill = try Self.measure(button, in: style).fill
        let chroma = max(fill.red, fill.green, fill.blue) - min(fill.red, fill.green, fill.blue)

        #expect(chroma < 0.06, "The fill is coloured: \(fill) in \(style.name)")
    }

    @Test(
        "The label of a button that is off keeps the system's grey",
        arguments: [ButtonEmphasis.standard, .destructive])
    func offLabel(emphasis: ButtonEmphasis) throws {
        let button = ActionButton("editor.action.saveAsCopy", emphasis: emphasis) {}.disabled(true)
        let pixels = try Pixels(of: button, in: .light)
        let coloured = pixels.count { red, green, blue in max(red, green, blue) - min(red, green, blue) > 0.25 }

        #expect(coloured == 0, "\(coloured) coloured pixels; the most colourful is \(pixels.mostColourful.hex)")
    }

    @Test("The words of a row that removes read on the row", arguments: [UIUserInterfaceStyle.light, .dark])
    func removalRow(style: UIUserInterfaceStyle) throws {
        let plain = Form { ActionRow("support.clear", role: .destructive) {} }
        let signed = Form { ActionRow("editor.entry.delete.experience", sign: .remove) {} }
        let ratio = try Self.labelRatio(of: plain, in: style)
        // The bin is red as well: it is left out, so that it cannot answer for the words
        let signedRatio = try Self.measure(signed, in: style, afterSign: true).ratio

        #expect(ratio >= 4.5, "The words reach \(ratio):1 in \(style.name)")
        #expect(signedRatio >= 4.5, "The words beside the bin reach \(signedRatio):1 in \(style.name)")
    }

    @Test("The price of a tip reads on its capsule", arguments: [UIUserInterfaceStyle.light, .dark])
    func price(style: UIUserInterfaceStyle) throws {
        let ratio = try Self.labelRatio(of: PriceCapsule("$0.99"), in: style)

        #expect(ratio >= 4.5, "The price reaches \(ratio):1 in \(style.name)")
    }

    @Test("The Done of the bar above the keyboard reads on the bar", arguments: [UIUserInterfaceStyle.light, .dark])
    func keyboardDone(style: UIUserInterfaceStyle) throws {
        let ratio = try Self.labelRatio(of: KeyboardDoneBar("import.done") {}, in: style)

        #expect(ratio >= 4.5, "The Done reaches \(ratio):1 in \(style.name)")
    }

    @Test("The Done at the top of a sheet is filled with the deep fill", arguments: [UIUserInterfaceStyle.light, .dark])
    func sheetDone(style: UIUserInterfaceStyle) throws {
        let sheet = NavigationStack {
            Color.clear.sheetTitleBar(
                Text(verbatim: "Sheet"), button: .done, words: "editor.done", actionIdentifier: "d") {}
        }
        let pixels = try Pixels(of: sheet, in: style)
        // The accent of dark mode is a bright mint: much more green than the deep fill holds
        let bright = pixels.count { red, green, _ in green > 0.7 && red < 0.3 }
        let deep = pixels.count { red, green, blue in red < 0.2 && (0.4...0.65).contains(green) && blue < 0.6 }

        #expect(bright == 0 && deep > 200, "\(bright) bright and \(deep) deep pixels in \(style.name)")
    }

    @Test(
        "The circle of the chosen design is the deep fill on the page",
        arguments: [UIUserInterfaceStyle.light, .dark])
    func chosenBadge(style: UIUserInterfaceStyle) throws {
        let card = LookCard("editor.done", sample: .page(nil), isChosen: true) {}
        let pixels = try Pixels(of: card, in: style)
        let deep = pixels.count { red, green, blue in red < 0.2 && (0.4...0.65).contains(green) && blue < 0.6 }

        #expect(deep > 50, "\(deep) deep pixels in \(style.name)")
    }

    // MARK: - Measuring

    private static func red(in pixels: Pixels) -> Int {
        pixels.count { red, green, blue in red - max(green, blue) > 0.25 }
    }

    private static func otherThanRed(in pixels: Pixels) -> Int {
        pixels.count { red, green, blue in
            max(red, green, blue) - min(red, green, blue) > 0.25 && max(green, blue) > red
        }
    }

    /// The contrast of the label on its fill. The fill is the commonest colour around the coloured pixels, in the box
    /// that holds them; the label is the coloured pixel that stands furthest from it, away from the smoothed edges.
    private static func labelRatio(of view: some View, in style: UIUserInterfaceStyle) throws -> Double {
        try measure(view, in: style).ratio
    }

    private static func measure(
        _ view: some View, in style: UIUserInterfaceStyle, afterSign: Bool = false
    ) throws -> (ratio: Double, fill: (red: Double, green: Double, blue: Double)) {
        let pixels = try Pixels(of: view, in: style)
        var coloured = pixels.colours.indices.filter { index in
            let colour = pixels.colours[index]
            return max(colour.red, colour.green, colour.blue) - min(colour.red, colour.green, colour.blue) > 0.25
        }
        if afterSign {
            // The sign stands apart from the words by more than a space between two words does
            let used = Set(coloured.map { $0 % pixels.width }).sorted()
            let start = try #require(zip(used, used.dropFirst()).first { $1 - $0 >= 8 }?.1, "No sign apart from the words")
            coloured = coloured.filter { $0 % pixels.width >= start }
        }
        let columns = coloured.map { $0 % pixels.width }
        let rows = coloured.map { $0 / pixels.width }
        let left = try #require(columns.min(), "Nothing coloured is drawn")
        let right = try #require(columns.max())
        let top = try #require(rows.min())
        let bottom = try #require(rows.max())
        var counts: [Int: Int] = [:]
        for row in top...bottom {
            for column in left...right {
                let colour = pixels.colours[row * pixels.width + column]
                let key = Int(colour.red * 255) << 16 | Int(colour.green * 255) << 8 | Int(colour.blue * 255)
                counts[key, default: 0] += 1
            }
        }
        let fill = try #require(counts.max { $0.value < $1.value }).key
        let ground = luminance(
            Double(fill >> 16) / 255, Double(fill >> 8 & 255) / 255, Double(fill & 255) / 255)
        let ratio = coloured.map { index in
            let colour = pixels.colours[index]
            let label = luminance(colour.red, colour.green, colour.blue)
            return (max(label, ground) + 0.05) / (min(label, ground) + 0.05)
        }.max() ?? 0
        return (ratio, (Double(fill >> 16) / 255, Double(fill >> 8 & 255) / 255, Double(fill & 255) / 255))
    }

    /// The relative luminance of WCAG 2
    private static func luminance(_ red: Double, _ green: Double, _ blue: Double) -> Double {
        0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    private static func linear(_ part: Double) -> Double {
        Double(Color.Resolved(red: Float(part), green: 0, blue: 0).linearRed)
    }
}
#endif
