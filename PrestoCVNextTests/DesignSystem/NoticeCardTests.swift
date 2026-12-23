#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// A notice is a card with a tile at its head (#702), drawn in a window of the test's own as `StatusLineTests` draws a
/// line. The tile keeps its colour in each appearance: red for a problem, a deep orange for a warning, a deep azure for
/// information, and the white symbol reads on each. The card stands out from its ground: white on the grey of a list or
/// a form, a light grey on the plain ground of a screen that stands alone, and the system's dark grey on black in dark
/// mode.
///
/// The window is drawn in the screen's wide colour space, so a pixel is not the exact value of its colour set: the
/// tests read what the colour says (its hue) and what it must do (white on it reaches 3:1), not its code.
@MainActor
@Suite("Notice card")
struct NoticeCardTests {
    /// The least two grounds differ in lightness, from 0 to 1, to tell a card from what it stands on: white on the grey
    /// of a list is 0.04.
    private static let groundStep = 0.02
    /// The fewest rows of the window's middle column that the card's ground takes: its two paddings and a line of words.
    private static let cardRows = 40

    @Test("The tile of a notice keeps its colour in each appearance", arguments: [UIUserInterfaceStyle.light, .dark])
    func tileColours(style: UIUserInterfaceStyle) throws {
        let problem = try Shade(Pixels(of: SymbolTile(.alert, colour: .problem, size: .notice), in: style).mostColourful)
        let warning = try Shade(Pixels(of: SymbolTile(.alert, colour: .warning, size: .notice), in: style).mostColourful)

        #expect(problem.isRed, "The tile of a problem is red in \(style.name): `\(problem)`.")
        #expect(warning.isOrange, "The tile of a warning is orange in \(style.name): `\(warning)`.")
        for shade in [problem, warning] {
            #expect(shade.contrastWithWhite >= 3, "White on the tile `\(shade)` reaches 3:1 in \(style.name).")
        }
    }

    @Test("A notice of a tone shows its tile; a notice with no tone shows none", arguments: [UIUserInterfaceStyle.light, .dark])
    func toneGivesTheTile(style: UIUserInterfaceStyle) throws {
        let toned = try Pixels(of: Self.grouped(InlineNotice(tone: .problem, actions: []) { Text(verbatim: "Words") }), in: style)
        let plain = try Pixels(of: Self.grouped(InlineNotice(actions: []) { Text(verbatim: "Words") }), in: style)

        let tile = try Shade(toned.mostColourful)
        #expect(tile.isRed, "A notice of tone problem shows a red tile in \(style.name): `\(tile)`.")
        #expect(plain.mostColourful.chroma < 0.12, "A notice with no tone shows `\(plain.mostColourful.hex)`.")
    }

    @Test("A notice that informs shows an azure tile, on which white reads",
          arguments: [UIUserInterfaceStyle.light, .dark])
    func informationTile(style: UIUserInterfaceStyle) throws {
        let notice = InlineNotice(tone: .information, actions: []) { Text(verbatim: "Words") }
        let tile = try Shade(Pixels(of: Self.grouped(notice), in: style).mostColourful)

        #expect(tile.isAzure, "A notice of tone information shows an azure tile in \(style.name): `\(tile)`.")
        #expect(tile.contrastWithWhite >= 3, "White on the tile `\(tile)` reaches 3:1 in \(style.name).")
    }

    @Test("A card stands out from the grey of a list or a form", arguments: [UIUserInterfaceStyle.light, .dark])
    func cardOnTheGroupedGround(style: UIUserInterfaceStyle) throws {
        let pixels = try Pixels(of: Self.grouped(InlineNotice(actions: []) { Text(verbatim: "Words") }), in: style)
        let card = Self.cardGround(in: pixels)

        #expect(card.rows >= Self.cardRows, "The card takes \(card.rows) rows of the middle column in \(style.name).")
        #expect(card.lightness - pixels.background > Self.groundStep,
                "The card is `\(card.lightness)` on the grey's `\(pixels.background)` in \(style.name): it must be lighter.")
    }

    @Test("A card stands out from the plain ground of a screen that stands alone", arguments: [UIUserInterfaceStyle.light, .dark])
    func cardOnThePlainGround(style: UIUserInterfaceStyle) throws {
        let column = VStack { InlineNotice(actions: []) { Text(verbatim: "Words") } }
            .screenColumn(.standalone)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(.background)
        let pixels = try Pixels(of: column, in: style)
        let card = Self.cardGround(in: pixels)

        #expect(card.rows >= Self.cardRows, "The card takes \(card.rows) rows of the middle column in \(style.name).")
        #expect(abs(card.lightness - pixels.background) > Self.groundStep,
                "The card is `\(card.lightness)` on the plain ground's `\(pixels.background)` in \(style.name).")
    }

    /// The notice at the top of a column on the grey of a grouped form, as the editor's notices stand.
    private static func grouped(_ notice: some View) -> some View {
        notice
            .padding(Spacing.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color.groupedBackground)
    }

    /// The card's ground, read down the middle of the window, where the words of a short notice do not reach: the
    /// lightness most of the rows that differ from the ground take, and how many rows take it. The safe area of the
    /// window moves the card down, so no fixed row is inside it.
    private static func cardGround(in pixels: Pixels) -> (lightness: Double, rows: Int) {
        var counts: [Double: Int] = [:]
        for row in 0..<pixels.height {
            let light = pixels.lightness(x: pixels.width / 2, y: row)
            if abs(light - pixels.background) > groundStep { counts[light, default: 0] += 1 }
        }
        let most = counts.max { $0.value < $1.value }
        return (most?.key ?? pixels.background, most?.value ?? 0)
    }
}

/// A colour read from a pixel: its hue, and the contrast of white on it as WCAG computes it.
private struct Shade: CustomStringConvertible {
    let red: Double
    let green: Double
    let blue: Double
    let description: String

    init(_ colour: Pixels.Colour) throws {
        let value = try #require(UInt32(colour.hex.dropFirst(), radix: 16), "A pixel's colour is `#RRGGBB`: \(colour.hex)")
        red = Double(value >> 16 & 255) / 255
        green = Double(value >> 8 & 255) / 255
        blue = Double(value & 255) / 255
        description = colour.hex
    }

    /// The hue, in degrees from 0 (red) through 30 (orange), 120 (green) and 210 (azure)
    private var hue: Double {
        let top = max(red, green, blue)
        let span = top - min(red, green, blue)
        guard span > 0 else { return 0 }
        let degrees: Double = switch top {
        case red: 60 * ((green - blue) / span)
        case green: 60 * ((blue - red) / span + 2)
        default: 60 * ((red - green) / span + 4)
        }
        return degrees < 0 ? degrees + 360 : degrees
    }

    private var chroma: Double { max(red, green, blue) - min(red, green, blue) }

    var isRed: Bool { chroma > 0.5 && (hue < 12 || hue > 348) }
    var isOrange: Bool { chroma > 0.5 && hue > 18 && hue < 45 }
    var isAzure: Bool { chroma > 0.5 && hue > 195 && hue < 225 }

    var contrastWithWhite: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return 1.05 / (luminance + 0.05)
    }
}
#endif
