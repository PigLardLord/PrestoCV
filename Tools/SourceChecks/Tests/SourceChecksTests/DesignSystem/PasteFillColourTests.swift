import Testing
import Foundation

// MARK: - The fill of the import's paste button

/// The import's main action is Import, filled, in the bar; Paste is a secondary action and must not look like a second
/// main one (#640). The system's paste button takes no button style: it draws its label in white on a fill of the tint,
/// the accent unless the code names another. So Paste takes a neutral grey of its own, `PasteButtonFill`, on which its
/// white label, a text, reaches 4.5:1 in every appearance (WCAG 1.4.3); on the dark-mode accent it stays under 3:1. The
/// check follows the code to the colour, as `FilledControlColourTests` does.
@Suite("The paste button - a neutral fill on which its white label reads")
struct PasteFillColourTests {

    /// The file that dresses the paste button: `pasteButtonDress()` gives it its tint
    private static let button = "PrestoCVNext/DesignSystem/Surfaces.swift"
    private static let definition = "PrestoCVNext/DesignSystem/FilledControl.swift"
    /// The tint the button takes, in its code
    private static let tint = try! NSRegularExpression(pattern: #"\.tint\(\.pasteButton\)"#)

    /// The name of the colour asset the paste button fills with: the one `Color.pasteButton` names when the button
    /// asks for it, else the accent.
    static func fillAsset() throws -> String {
        guard FilledControlColourTests.hasTint(tint, in: try Repository.text(button)) else { return "AccentColor" }
        let source = try Repository.text(definition)
        let name = try NSRegularExpression(
            pattern: #"static var pasteButton: Color \{\s*Color\(ColorResource\(name: "([A-Za-z]+)""#)
        let match = try #require(name.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)),
                                 "\(definition) defines Color.pasteButton")
        return (source as NSString).substring(with: match.range(at: 1))
    }

    @Test("Paste fills with a grey of its own, neither the accent nor the fill of the bar's filled controls")
    func pasteFillsWithANeutralGrey() throws {
        let asset = try Self.fillAsset()
        #expect(asset == "PasteButtonFill", "\(Self.button) fills with \(asset)")
        for variant in try FilledControlColourTests.variants(ofAsset: asset) {
            let channels = [variant.red, variant.green, variant.blue]
            #expect(channels.max()! - channels.min()! < 0.06, "\(asset) \(variant.appearances) is a grey: \(channels)")
        }
    }

    @Test("The paste button takes the shared dress, so the check of its fill covers it")
    func thePasteButtonTakesTheSharedDress() throws {
        let file = "PrestoCVNext/Platform/PasteImportButton.swift"
        let source = try Repository.text(file)
        #expect(FilledControlColourTests.calls(".pasteButtonDress()", in: source),
                "`\(file)` no longer dresses the paste button through pasteButtonDress(), so the check of white on its fill does not cover it.")
    }

    @Test("White on the fill of Paste reaches 4.5:1 in every appearance of the fill")
    func whiteOnTheFillReadsAsText() throws {
        let asset = try Self.fillAsset()
        for variant in try FilledControlColourTests.variants(ofAsset: asset) {
            let contrast = FilledControlColourTests.contrastOfWhite(on: variant)
            let reached = String(format: "%.2f", contrast)
            #expect(contrast >= 4.5, "\(asset) \(variant.appearances): white on it reaches \(reached):1")
        }
    }
}
