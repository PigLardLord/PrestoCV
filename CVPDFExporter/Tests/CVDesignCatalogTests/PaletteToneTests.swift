import Testing
@testable import CVDesignCatalog

@Suite("#1052 · the pale tones of a palette")
struct PaletteToneTests {
    private static let white = HexColor("#FFFFFF")!, black = HexColor("#111111")!, blue = HexColor("#1F3A5F")!

    @Test("a palette's line is paler than its main colour", arguments: NamedPalette.allCases)
    func paleLine(name: NamedPalette) { #expect(name.palette.line.luminance > name.palette.primary.luminance) }

    /// A design may leave the page's ground out and print on white paper.
    @Test("text and primary read on white paper in every named palette", arguments: NamedPalette.allCases)
    func onPaper(name: NamedPalette) {
        #expect(name.palette.text.contrast(with: Self.white) >= 4.5 && name.palette.primary.contrast(with: Self.white) >= 4.5)
    }

    @Test("a tint on which the text or the main colour does not read makes no palette")
    func unreadableTint() {
        #expect(Palette(primary: Self.blue, text: Self.black, background: Self.white, tint: Self.white) != nil)
        #expect(Palette(primary: Self.blue, text: Self.black, background: Self.white, tint: HexColor("#7A8CA5")!) == nil)
        #expect(Palette(primary: Self.black, text: Self.blue, background: Self.white, tint: HexColor("#7A8CA5")!) == nil)
    }

    @Test("a palette that names no tones has its ground and its main colour in their place")
    func unnamed() throws {
        let palette = try #require(Palette(primary: Self.blue, text: Self.black, background: Self.white))
        #expect(palette.tint == Self.white && palette.line == Self.blue)
    }

    @Test("no text takes a tone, and a ground takes no line", arguments: [
        "color:var(--color-tint)", "color:var(--color-line)", "background-color:var(--color-line)", "border-color:var(--color-tint)"
    ])
    func misplaced(declaration: String) { #expect(rejected(".cv-name{\(declaration)}")) }
}
