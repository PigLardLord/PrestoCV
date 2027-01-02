import Testing
import Foundation
import CVDesignCatalog

@Suite("named palettes and font schemes (#125)")
struct NamedPaletteTests {
    @Test("the named palettes are the five colour names, in this order")
    func names() {
        #expect(NamedPalette.allCases.map(\.rawValue) == ["ink", "slate", "ocean", "plum", "bordeaux"])
    }

    @Test("each named palette has its colours, and passes the public contrast rule", arguments: [
        (NamedPalette.ink, "#000000", "#000000", "#FFFFFF", "#F2F2F2", "#BFBFBF"),
        (NamedPalette.slate, "#2C3E50", "#2C3E50", "#FFFFFF", "#EDF0F3", "#BDC5CD"),
        (NamedPalette.ocean, "#1E40AF", "#1F2937", "#E0E7FF", "#E0E7FF", "#B4C0E4"),
        (NamedPalette.plum, "#6B46C1", "#1F2937", "#FEF3C7", "#FEF3C7", "#CDBFEA"),
        (NamedPalette.bordeaux, "#7A2438", "#2B2729", "#FFFFFF", "#F7EFF0", "#CDBFC2"),
    ])
    func colours(named: NamedPalette, primary: String, text: String, background: String, tint: String, line: String) throws {
        let built = Palette(primary: try #require(HexColor(primary)), text: try #require(HexColor(text)),
                            background: try #require(HexColor(background)), tint: try #require(HexColor(tint)),
                            line: try #require(HexColor(line)))
        #expect(named.palette == built)
    }

    @Test("every named palette, whatever the table above lists, rebuilds through the public checked initialisers", arguments: NamedPalette.allCases)
    func rebuilt(named: NamedPalette) throws {
        let palette = named.palette
        let values = [palette.primary, palette.text, palette.background, palette.tint, palette.line].compactMap { HexColor($0.value) }
        try #require(values.count == 5)
        #expect(Palette(primary: values[0], text: values[1], background: values[2], tint: values[3], line: values[4]) == palette,
                "\(named.rawValue) is not readable")
    }

    @Test("Avenir prints each letter as a glyph of its own, and the other schemes are as they were (#1052)")
    func lettersOfAvenir() {
        #expect(FontScheme.allCases.filter { $0.customProperties.contains("font-variant-ligatures:none") } == [.avenir])
    }

    @Test("the identifiers of palettes and font schemes are their raw values, and round-trip through JSON")
    func identifiers() throws {
        struct Choice: Codable, Equatable { var palette: NamedPalette, fonts: FontScheme }
        for named in NamedPalette.allCases {
            #expect(NamedPalette(rawValue: named.rawValue) == named)
        }
        #expect(FontScheme.allCases.map(\.rawValue) == ["system", "serif", "rounded", "avenir"])
        for named in NamedPalette.allCases {
            for fonts in FontScheme.allCases {
                let choice = Choice(palette: named, fonts: fonts)
                let json = try JSONEncoder().encode(choice)
                #expect(try JSONDecoder().decode(Choice.self, from: json) == choice)
            }
        }
        let json = try JSONEncoder().encode(Choice(palette: .ocean, fonts: .serif))
        #expect(try JSONDecoder().decode([String: String].self, from: json) == ["palette": "ocean", "fonts": "serif"])
    }

    @Test("an identifier the catalog does not know names no palette or font scheme", arguments: ["", "Ink", "minimal", "ink ", "ink\n"])
    func unknown(identifier: String) {
        #expect(NamedPalette(rawValue: identifier) == nil)
        #expect(FontScheme(rawValue: identifier) == nil)
    }
}
