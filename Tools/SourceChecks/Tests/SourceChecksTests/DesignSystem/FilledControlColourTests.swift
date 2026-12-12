import Testing
import Foundation

// MARK: - The fill of a filled control

/// A filled control of a bar (the editor's Done, the export sheet's Share) draws a white glyph on a fill (#622). The accent of
/// dark mode, #00DAC3, is bright: white on it reaches about 1.8:1, below the 3:1 a graphic needs (WCAG 1.4.11). The two controls
/// take the fill of `FilledControlFill` instead, the deep Mint of the light-mode accent, on which white reaches about 4.5:1 in
/// both modes. The check follows the code to the colour: the fill a control takes is the one `Color.filledControl` names, and
/// a control that names none fills with the accent, as the system does.
@Suite("Filled controls - the white glyph on the fill reads as a graphic")
struct FilledControlColourTests {

    // MARK: - Colours

    private static let catalog = "PrestoCV/Assets.xcassets/"
    private static let definition = "PrestoCVNext/DesignSystem/FilledControl.swift"

    /// The files of the controls that fill, with the code that gives each its fill: the editor bar's Done, which is the Edit
    /// button in its Done state (the tint takes `Color.filledControl` under `isEditing`), the main bar button of a screen
    /// such as Share (`prominentBarButton()`: the tint comes straight after the prominent style), and the preferred way on
    /// of a notice or a screen (`ActionButton`, likewise).
    private static let controls: [(path: String, tint: NSRegularExpression)] = [
        ("PrestoCVNext/Platform/EditRowsButton.swift",
         try! NSRegularExpression(pattern: #"\.tint\([^\n]*isEditing[^\n]*Color\.filledControl"#)),
        ("PrestoCVNext/DesignSystem/Surfaces.swift",
         try! NSRegularExpression(pattern: #"\bbuttonStyle\(\.glassProminent\)\s*\.tint\(\.filledControl\)"#)),
        ("PrestoCVNext/DesignSystem/ActionButton.swift",
         try! NSRegularExpression(pattern: #"\.buttonStyle\(\.borderedProminent\)\s*\.tint\(\.filledControl\)"#)),
    ]

    /// One colour of an asset: its red, green and blue from 0 to 1, with the appearances it is for.
    struct Variant: Equatable {
        let red: Double
        let green: Double
        let blue: Double
        let appearances: [String]
    }

    /// The colours of a colour set, each with its appearances (none: the default one).
    static func variants(ofAsset name: String) throws -> [Variant] {
        let data = Data(try Repository.text("\(catalog)\(name).colorset/Contents.json").utf8)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let colors = try #require(json["colors"] as? [[String: Any]])
        return try colors.map { entry in
            let color = try #require(entry["color"] as? [String: Any])
            let components = try #require(color["components"] as? [String: Any])
            let appearances = (entry["appearances"] as? [[String: String]] ?? []).compactMap { $0["value"] }
            return Variant(
                red: try component("red", in: components), green: try component("green", in: components),
                blue: try component("blue", in: components), appearances: appearances
            )
        }
    }

    /// A component as the catalog writes it: "0x85" or a decimal from 0 to 1.
    private static func component(_ name: String, in components: [String: Any]) throws -> Double {
        let text = try #require(components[name] as? String)
        if text.hasPrefix("0x") { return Double(try #require(Int(text.dropFirst(2), radix: 16))) / 255 }
        return try #require(Double(text))
    }

    /// The relative luminance of WCAG 2.2.
    static func luminance(_ colour: Variant) -> Double {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(colour.red) + 0.7152 * linear(colour.green) + 0.0722 * linear(colour.blue)
    }

    /// The contrast of two colours as WCAG 2.2 gives it, the lighter over the darker: `(Lmax + 0.05) / (Lmin + 0.05)`.
    static func contrast(_ a: Variant, _ b: Variant) -> Double {
        let (first, second) = (luminance(a), luminance(b))
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    /// The contrast of white on `fill`.
    static func contrastOfWhite(on fill: Variant) -> Double {
        1.05 / (luminance(fill) + 0.05)
    }

    /// The name of the colour asset a control of `path` fills with: the one `Color.filledControl` names when the file asks for
    /// it, else the accent.
    static func fillAsset(ofControlIn path: String, tint: NSRegularExpression) throws -> String {
        guard hasTint(tint, in: try Repository.text(path)) else { return "AccentColor" }
        let source = try Repository.text(definition)
        let name = try NSRegularExpression(
            pattern: #"static var filledControl: Color \{\s*Color\(ColorResource\(name: "([A-Za-z]+)""#)
        let match = try #require(name.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)), "\(definition) defines Color.filledControl")
        return (source as NSString).substring(with: match.range(at: 1))
    }

    /// Whether the code of `source`, comments left out, has the tint that gives the control its fill.
    static func hasTint(_ tint: NSRegularExpression, in source: String) -> Bool {
        let code = SwiftCode(source).code.joined(separator: "\n")
        return tint.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)) != nil
    }

    /// Whether the code of `source`, comments and the text of strings left out, holds `call` (`.prominentBarButton()`).
    static func calls(_ call: String, in source: String) -> Bool {
        SwiftCode(source).skeleton.joined(separator: "\n").contains(call)
    }

    // MARK: - Tests

    @Test("the fill of a control is found in its code: a tint in a comment, or on another view, is not the fill")
    func tintIsRead() {
        let share = Self.controls[1].tint
        let done = Self.controls[0].tint

        #expect(Self.hasTint(share, in: "func prominentBarButton() -> some View {\n    buttonStyle(.glassProminent)\n        .tint(.filledControl)\n}"))
        #expect(!Self.hasTint(share, in: "func prominentBarButton() -> some View {\n    buttonStyle(.glassProminent)\n    // .tint(.filledControl)\n}"))
        #expect(!Self.hasTint(share, in: "func prominentBarButton() -> some View {\n    tint(.filledControl)\n        .buttonStyle(.glassProminent)\n}"))
        #expect(Self.hasTint(done, in: "EditButton()\n    .tint(editMode?.wrappedValue.isEditing == true ? Color.filledControl : nil)"))
        #expect(!Self.hasTint(done, in: "EditButton()\n    // .tint(editMode?.wrappedValue.isEditing == true ? Color.filledControl : nil)"))
        #expect(!Self.hasTint(done, in: "EditButton()\n    .tint(Color.filledControl)"))
    }

    @Test("The bar buttons of Export and Import take the shared look, so the check of the fill covers them")
    func theBarButtonsUseTheSharedLook() throws {
        for file in ["PrestoCVNext/Features/Export/ExportSheetView.swift", "PrestoCVNext/Features/Import/ImportView.swift"] {
            let source = try Repository.text(file)
            #expect(Self.calls(".prominentBarButton()", in: source),
                    "`\(file)` no longer fills its main bar button through prominentBarButton(), so the check of white on the fill does not cover it.")
        }
    }

    @Test("A call of the shared look is read in the code: one in a comment or in a string is no call")
    func sharedLookIsReadInTheCode() {
        let call = ".prominentBarButton()"

        #expect(Self.calls(call, in: "Button(\"Share\") {}\n    .prominentBarButton()"))
        #expect(!Self.calls(call, in: "Button(\"Share\") {}\n    // .prominentBarButton()\n    .buttonStyle(.plain)"))
        #expect(!Self.calls(call, in: "Button(\"Share\") {}\n    /* .prominentBarButton() */"))
        #expect(!Self.calls(call, in: "let note = \".prominentBarButton()\""))
    }

    @Test("the contrast of white is the one WCAG gives: 21:1 on black, 1:1 on white, 1.8:1 on the dark-mode accent")
    func contrastIsRight() {
        let black = Variant(red: 0, green: 0, blue: 0, appearances: [])
        let white = Variant(red: 1, green: 1, blue: 1, appearances: [])
        let accent = Variant(red: 0, green: 218 / 255, blue: 195 / 255, appearances: [])
        let deep = Variant(red: 0, green: 133 / 255, blue: 117 / 255, appearances: [])

        #expect(abs(Self.contrastOfWhite(on: black) - 21) < 0.01)
        #expect(abs(Self.contrastOfWhite(on: white) - 1) < 0.01)
        #expect(abs(Self.contrastOfWhite(on: accent) - 1.78) < 0.01)
        #expect(abs(Self.contrastOfWhite(on: deep) - 4.55) < 0.01)
    }

    @Test("each filled control takes the fill of Color.filledControl, as the code gives it")
    func controlsTakeTheFilledControlFill() throws {
        for (path, tint) in Self.controls {
            #expect(try Self.fillAsset(ofControlIn: path, tint: tint) == "FilledControlFill", "\(path) has no tint of Color.filledControl")
        }
    }

    @Test("white on the fill of each filled control reaches 3:1 in every appearance of the fill")
    func whiteOnTheFillReadsAsAGraphic() throws {
        for (path, tint) in Self.controls {
            let asset = try Self.fillAsset(ofControlIn: path, tint: tint)
            for variant in try Self.variants(ofAsset: asset) {
                let contrast = Self.contrastOfWhite(on: variant)
                #expect(
                    contrast >= 3,
                    "\(path) fills with \(asset) \(variant.appearances): white on it reaches \(String(format: "%.2f", contrast)):1, under 3:1"
                )
            }
        }
    }
}
