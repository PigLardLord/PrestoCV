import SwiftUI

// The colour roles. A screen names a role or a SwiftUI style (`.primary`, `.secondary`, `.tint`, `.background`) and
// never a hue, a colour set or a platform colour: the colour family of `LookValuesTests` refuses them outside this file
// and `FilledControl.swift`. A role is named for what it marks, not for its hue, and never takes the name the build
// makes for a colour set (`AssetSymbolClashTests`). A role lands here with its first user.

extension ShapeStyle where Self == Color {
    /// The symbol of a bar's button that starts something new, such as the plus of the list: the accent. The system
    /// draws the symbols of a bar in the colour of text unless the button names one.
    static var startSymbol: Color { Color(ColorResource(name: "AccentColor", bundle: .main)) }
    /// The mark of something that went wrong: a field that cannot be read, a share that did not go through
    static var statusProblem: Color { .red }
    /// The mark of something that works and lacks a part, such as a CV whose import left details out: an amber deep
    /// enough to reach 3:1 on a row in light, and the system's orange in dark (`CautionMarkColor`, #702)
    static var statusCaution: Color { Color(ColorResource(name: "CautionMarkColor", bundle: .main)) }
    /// The fill of a swipe action that removes what the person made. The system draws its symbol in white.
    static var destructiveFill: Color { .red }
    /// The bin of a row that removes an entry: the same red as the row's words (`borderedRemovalLabel`)
    static var removalMark: Color { Color(ColorResource(name: "RemovalLabelText", bundle: .main)) }
    /// The label of a bordered button, and the price of a tip on its capsule: the accent, deep enough in light mode to
    /// reach 4.5:1 on the system's grey fill (#730). The accent itself stays for what stands on a plain row.
    static var borderedLabel: Color { Color(ColorResource(name: "BorderedLabelText", bundle: .main)) }
    /// The label of a bordered button that removes, and the words of a row that removes: a red that reaches 4.5:1 on
    /// the button's fill and on a row in light and in dark, where the system's red does not (#730)
    static var borderedRemovalLabel: Color { Color(ColorResource(name: "RemovalLabelText", bundle: .main)) }
    /// The Done of the bar above the keyboard: the deep accent of a bordered button's label, on the grey of the bar
    static var keyboardDone: Color { Color(ColorResource(name: "BorderedLabelText", bundle: .main)) }
    /// The sign of a row that adds an entry: a green deep enough to reach 3:1 on a row (`PositiveMarkColor`, #696)
    static var addMark: Color { Color(ColorResource(name: "PositiveMarkColor", bundle: .main)) }
    /// The mark of work the store holds, beside "Saved on this device" in the editor's bar: the same green, on the bar
    static var savedMark: Color { Color(ColorResource(name: "PositiveMarkColor", bundle: .main)) }
    /// The fill of a swipe action that does not remove, such as Duplicate in the CV list. The system draws its symbol
    /// in white, so the fill is one deep teal in every appearance: white on the bright accent of dark mode reaches
    /// about 1.8:1.
    static var swipeFill: Color { Color(ColorResource(name: "SwipeActionColor", bundle: .main)) }
    /// The tile of the large tip, a dark amber: one value in every appearance, on which the white symbol reads
    static var amberTile: Color { Color(ColorResource(name: "AmberTileFill", bundle: .main)) }
    /// The ground of the selected row of a list beside its page: a light wash of the accent under the row's own words
    static var accentWash: Color { Color(ColorResource(name: "AccentWashFill", bundle: .main)) }
    /// The tile of a row in azure, such as the scan among the ways to start: one deep value in every appearance, on
    /// which the white symbol reads
    static var azureTile: Color { Color(ColorResource(name: "AzureTileFill", bundle: .main)) }
    /// The ground of the app's welcome, the deep green of the brand, on which white words read
    static var brand: Color { Color(ColorResource(name: "BrandFill", bundle: .main)) }
    /// The white of a page, as it prints, such as the page of a design's sample in the look picker. It stays white in
    /// dark mode, as the page does.
    static var paper: Color { .white }
    /// The ground of a card that stands on the grey of a grouped list or form: the ground of the list's own rows, so
    /// that a card in a section of its own reads as that section
    static var cardGround: Color { .groupedRowBackground }
    /// The ground of a chip, such as a skill in the editor (#697): the grey of the system's quiet fill on a row, one
    /// value for each mode
    static var chipFill: Color { Color(ColorResource(name: "ChipGround", bundle: .main)) }
    /// The words of a chip: the system's primary colour, black or white
    static var chipInk: Color { .primary }
    /// The level of a skill after its name on a chip: a grey deep enough to reach 4.5:1 on the chip's ground.
    /// Also what the chat says of a question passed over, on the ground of a form
    static var chipLevelInk: Color { Color(ColorResource(name: "ChipLevelText", bundle: .main)) }
    /// The ground of the word that stands in the gap of a phrase, such as "how many?" (#720): a light amber, which says
    /// that a value of the person's goes there
    static var gapFill: Color { Color(ColorResource(name: "PhraseGapGround", bundle: .main)) }
    /// The word that stands in the gap of a phrase, on `gapFill`: a deep amber that reaches 4.5:1 on it
    static var gapInk: Color { Color(ColorResource(name: "PhraseGapText", bundle: .main)) }
    /// The ground of a card that stands on the plain ground of a screen alone, such as the empty list, where white
    /// would not show on white
    static var plainCardGround: Color { .plainRaisedBackground }
    /// The tile of a section in cyan, such as the profiles' in the editor: one deep value in every appearance, on which
    /// the white symbol reads
    static var cyanTile: Color { Color(ColorResource(name: "CyanTileFill", bundle: .main)) }
    /// The tile of a section in green, such as the languages' in the editor: one deep value in every appearance, on
    /// which the white symbol reads
    static var greenTile: Color { Color(ColorResource(name: "GreenTileFill", bundle: .main)) }
    /// The tile of a row in grey, such as the blank CV among the ways to start: one value in every appearance, on
    /// which the white symbol reads
    static var greyTile: Color { Color(ColorResource(name: "GreyTileFill", bundle: .main)) }
    /// The tile of the source code, near black: a lighter grey in dark mode, where the row itself is near black
    static var inkTile: Color { Color(ColorResource(name: "InkTileFill", bundle: .main)) }
    /// The tile of a section in a blue violet, such as the summary's in the editor: one deep value in every appearance,
    /// on which the white symbol reads
    static var irisTile: Color { Color(ColorResource(name: "IrisTileFill", bundle: .main)) }
    /// The tile of a section in mint, such as the certifications' in the editor: one deep value in every appearance, on
    /// which the white symbol reads
    static var mintTile: Color { Color(ColorResource(name: "MintTileFill", bundle: .main)) }
    /// The tile of a section in pink, such as the interests' in the editor: one deep value in every appearance, on
    /// which the white symbol reads
    static var pinkTile: Color { Color(ColorResource(name: "PinkTileFill", bundle: .main)) }
    /// The tile of a notice of something that went wrong
    static var problemTile: Color { Color(ColorResource(name: "ProblemTileFill", bundle: .main)) }
    /// The words that say something of the person's waits for them, such as an answer to write again in the coach's
    /// chat, on the ground of a form: an amber deep enough to reach 4.5:1 there (`WaitingText`, #968)
    static var waitingInk: Color { Color(ColorResource(name: "WaitingText", bundle: .main)) }
    /// The tile of a section in violet, such as the skills' in the editor: one deep value in every appearance, on which
    /// the white symbol reads
    static var violetTile: Color { Color(ColorResource(name: "VioletTileFill", bundle: .main)) }
    /// The tile of a notice of something that works and lacks a part
    static var warningTile: Color { Color(ColorResource(name: "WarningTileFill", bundle: .main)) }
    /// The symbol on a tile, which reaches 3:1 on the colour of every tile; also the white words of the welcome on the
    /// brand's green
    static var tileSymbol: Color { .white }
}

extension PagePalette {
    /// The two colours of a CV's own palette, from the red, green and blue the palette gives for each, from 0 to 1. They
    /// are content of the CV, drawn as its PDF prints them, so no role names them.
    init(ink: (red: Double, green: Double, blue: Double), page: (red: Double, green: Double, blue: Double)) {
        self.init(ink: Self.colour(ink), page: Self.colour(page))
    }

    private static func colour(_ rgb: (red: Double, green: Double, blue: Double)) -> Color {
        Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}
