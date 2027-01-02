import SwiftUI
import Testing
@testable import PrestoCV

/// The rows and buttons of the design system that take a tap (#729, HIG: Buttons, Layout), the look cards and the
/// button at the bottom of a sheet (#699) among them: each is at least as tall as the smallest tap target at every text
/// size, the button laid over content and the one that hides a notice card are as wide too, and an action row takes the
/// width of its column. `ListRow` is here too: the selection of its list takes the tap, and the row sets its own height
/// (#694). `PageLinkRow` and the form of `ActionRow` with a sign are not measured for their height: the system's list
/// gives each its row, and a renderer cannot lay out a list.
@Suite("Tappable rows: never under the smallest tap target, at any text size")
@MainActor
struct TappableRowTests {

    #if os(iOS)
    /// The pieces measured, each with the name the failure shows: the rows of each kind, a value menu in each of its
    /// forms, the button laid over content and the button that hides a notice card.
    private func pieces() throws -> [(name: String, view: AnyView)] {
        let page = try #require(URL(string: "https://example.com"), "The test builds the link's address")
        let rows: [(name: String, view: AnyView)] = [
            (name: "ActionRow with words", view: AnyView(ActionRow("support.with") {})),
            (name: "ActionRow with a symbol", view: AnyView(ActionRow("support.share", symbol: .share) {})),
            (name: "ActionRow that removes", view: AnyView(ActionRow("support.clear", role: .destructive) {})),
            (name: "TickRow chosen", view: AnyView(TickRow(isSelected: true, action: {}) { Text(verbatim: "a") })),
            (name: "TickRow not chosen", view: AnyView(TickRow(isSelected: false, action: {}) { Text(verbatim: "a") })),
            (name: "SwitchRow", view: AnyView(SwitchRow(isOn: .constant(true)) { Text(verbatim: "a") })),
            (name: "LinkRow",
             view: AnyView(LinkRow("support.without", hint: "support.without.hint", destination: page))),
            (name: "LinkRow with a tile",
             view: AnyView(LinkRow("settings.privacy", symbol: .privacy, colour: TileColour.azure,
                                   hint: "settings.privacy.hint", destination: page))),
            (name: "ActionRow with a price", view: AnyView(Self.priced(isBuying: false))),
            (name: "ActionRow while it buys", view: AnyView(Self.priced(isBuying: true))),
            (name: "DisclosureRow closed",
             view: AnyView(DisclosureRow("support.preview", identifier: "a", isExpanded: .constant(false)) {
                 Text(verbatim: "b")
             })),
            (name: "RowText, which stands where a row was", view: AnyView(RowText("support.empty"))),
            (name: "OverlayIconButton", view: AnyView(Self.overlay)),
            (name: "ListRow with a title alone", view: AnyView(ListRow("a", detail: "", note: nil, status: nil))),
            (name: "ListRow with every line",
             view: AnyView(ListRow("a", detail: "b", note: "list.delete.message",
                                   status: StatusLine("list.row.incomplete", tone: .caution)))),
            (name: "ChoiceRow that leads the others",
             view: AnyView(ChoiceRow("start.coach", detail: "start.coach.detail", symbol: .coach,
                                     colour: TileColour.accent, size: TileSize.prominent) {})),
            (name: "QuickPick", view: AnyView(QuickPick(verbatim: "a") {})),
            (name: "QuickPick with a flag", view: AnyView(QuickPick(verbatim: "a", flag: "🇮🇹") {})),
            (name: "QuickPick chosen", view: AnyView(QuickPick(verbatim: "a", isChosen: true) {})),
            (name: "ChatBubble with an answer",
             view: AnyView(ChatBubble(answer: "a", hint: "coach.change.hint") {})),
            (name: "ChatBubble passed over",
             view: AnyView(ChatBubble(skipped: "coach.skipped", hint: "coach.change.hint") {})),
            (name: "QuickPick in a row", view: AnyView(QuickPick(verbatim: "a", ground: .row) {})),
            (name: "AnswerRow",
             view: AnyView(AnswerRow(
                "readyLines.answer.no", question: "coach.flag.haccp",
                action: NoticeAction("readyLines.answer.change") {}))),
            (name: "MiniButton", view: AnyView(MiniButton("readyLines.putIn", emphasis: .preferred) {})),
            (name: "MiniButton that fills its place",
             view: AnyView(MiniButton(filling: "corrections.use") {})),
            (name: "TintedButton",
             view: AnyView(TintedButton(NoticeAction("corrections.edit") {}, symbol: .changeText))),
            (name: "MoreRow", view: AnyView(MoreRow("readyLines.title") {})),
            (name: "CopyRow",
             view: AnyView(CopyRow(
                verbatim: "a", copy: "import.review.copy", copied: "import.review.copied", isCopied: false,
                hint: "readyLines.examples.hint", actionIdentifier: "a") {})),
            (name: "OfferRow", view: AnyView(Self.offer)),
            (name: "ChatSendButton",
             view: AnyView(ChatSendButton(
                 ChatSending(words: "coach.send", isReady: true, actionIdentifier: "a", perform: {})))),
            (name: "NoticeDismissButton", view: AnyView(Self.dismissal)),
            (name: "ListRow with a small page", view: AnyView(ListRow("a", detail: "", note: nil, status: nil,
                                                                     leading: .page(nil, .small)))),
            (name: "QuietCapsuleButton",
             view: AnyView(QuietCapsuleButton("list.action.export", symbol: .export, label: "list.action.export") {})),
            (name: "ReviewRow",
             view: AnyView(ReviewRow("import.review.field.name", value: "a",
                                     reason: "import.review.reason.order") {})),
            (name: "CopyPill",
             view: AnyView(CopyPill("import.review.copy", copied: "import.review.copied", isCopied: false) {})),
            (name: "NoticeLeadRow",
             view: AnyView(NoticeLeadRow(NoticeLead(NoticeAction("import.notice.checks") {}, count: 2)))),
            (name: "BottomButton", view: AnyView(BottomButton("export.share", symbol: .share) {})),
            (name: "LookCard with a page", view: AnyView(LookCard("design.modern", sample: .page(nil), isChosen: true) {})),
            (name: "LookCard with a colour",
             view: AnyView(LookCard("palette.ocean", sample: .colours([SampleColour(red: 0, green: 0.4, blue: 0.6)]),
                                    isChosen: false) {})),
            (name: "LookCard with letters", view: AnyView(LookCard("fonts.serif", sample: .letters(.serif), isChosen: false) {})),
        ]
        let menus = ValueMenuForm.allCases.map { form -> (name: String, view: AnyView) in
            let menu = ValueMenu("editor.field.level", selection: .constant(1), form: form) {
                Text(verbatim: "1").tag(1)
            }
            return (name: "ValueMenu \(form)", view: AnyView(menu))
        }
        let marks = StateMark.allCases.map { mark -> (name: String, view: AnyView) in
            (name: "StateMarkRow \(mark)", view: AnyView(StateMarkRow(mark, action: {}) { Text(verbatim: "a") }))
        }
        return rows + menus + marks
    }

    /// The row of a tip, as the tip page shows it
    private static func priced(isBuying: Bool) -> some View {
        ActionRow(action: {}) {
            PricedWords("settings.tips.small", symbol: .smallTip, colour: TileColour.orange, price: "€1",
                        isBuying: isBuying)
        }
    }

    /// The card of the phrases for the person's trade, as the editor shows it (#720)
    private static var offer: OfferRow {
        OfferRow("readyLines.title", line: "readyLines.card.none", symbol: .readyPhrases, colour: TileColour.accent,
                 opening: NoticeAction("readyLines.title") {}, dismissal: NoticeAction("readyLines.card.hide") {})
    }

    /// The button laid over content, as the corner of the PDF's pages shows it
    private static var overlay: OverlayIconButton {
        OverlayIconButton(.expand, label: "export.preview.open \(2)") {}
    }

    @Test("A row or a button that takes a tap is never under the smallest tap target",
          arguments: DynamicTypeSize.allCases)
    func neverUnderTheTapTarget(_ textSize: DynamicTypeSize) throws {
        for piece in try pieces() {
            let height = try laidOutSize(of: piece.view, at: textSize).height
            let message = "`\(piece.name)` at `\(textSize)`: `\(height)` points tall; a tap target is at least "
                + "`\(TapTarget.minimumHeight)`."

            #expect(height >= TapTarget.minimumHeight, Comment(rawValue: message))
        }
    }

    /// The button that hides a notice card, as the notice of the files not opened shows it
    private static var dismissal: NoticeDismissButton {
        NoticeDismissButton(NoticeAction("list.hide") {})
    }

    @Test("The button laid over content is as wide as the smallest tap target", arguments: DynamicTypeSize.allCases)
    func overlayButtonIsWideEnough(_ textSize: DynamicTypeSize) throws {
        let width = try laidOutSize(of: Self.overlay, at: textSize).width
        let message = "`OverlayIconButton` at `\(textSize)`: `\(width)` points wide; a tap target is at least "
            + "`\(TapTarget.minimumHeight)`."

        #expect(width >= TapTarget.minimumHeight, Comment(rawValue: message))
    }

    @Test("The button that hides a notice card is as wide as the smallest tap target", arguments: DynamicTypeSize.allCases)
    func dismissButtonIsWideEnough(_ textSize: DynamicTypeSize) throws {
        let width = try laidOutSize(of: Self.dismissal, at: textSize).width
        let message = "`NoticeDismissButton` at `\(textSize)`: `\(width)` points wide; a tap target is at least "
            + "`\(TapTarget.minimumHeight)`."

        #expect(width >= TapTarget.minimumHeight, Comment(rawValue: message))
    }

    /// The card of the person at the top of the editor (#696), with no line under the name and with every line: an
    /// `ActionRow`, never under the smallest tap target, and as wide as its column.
    @Test("The name card is never under the smallest tap target and takes the width", arguments: DynamicTypeSize.allCases)
    func nameCardIsTallAndWide(_ textSize: DynamicTypeSize) throws {
        let cards = [
            ("a name alone", NameCard(
                name: nil, placeholder: "editor.card.placeholder", detail: nil, lines: [], look: nil, label: "a") {}),
            ("every line", NameCard(
                name: "a", placeholder: "editor.card.placeholder", detail: "b",
                lines: [(symbol: .email, text: "c"), (symbol: .phone, text: "d"), (symbol: .location, text: "e")],
                look: nil, label: "a") {}),
        ]
        for (name, card) in cards {
            let size = try laidOutSize(of: card, at: textSize)

            #expect(size.height >= TapTarget.minimumHeight,
                    "`NameCard` with \(name) at `\(textSize)`: `\(size.height)` points tall.")
            #expect(size.width == 360, "`NameCard` with \(name) is `\(size.width)` points wide in a column of 360.")
        }
    }

    @Test("The words that open a page beside its subject are at least a tap target tall and wide",
          arguments: DynamicTypeSize.allCases)
    func pageLinkButtonIsATapTarget(_ textSize: DynamicTypeSize) throws {
        let size = try laidOutSize(of: PageLinkButton("look.seeAll", page: "look.all.title") {}, at: textSize)
        let message = "`PageLinkButton` at `\(textSize)`: `\(size)`; a tap target is at least "
            + "`\(TapTarget.minimumHeight)` on each side."

        let isATapTarget = size.height >= TapTarget.minimumHeight && size.width >= TapTarget.minimumHeight
        #expect(isATapTarget, Comment(rawValue: message))
    }

    @Test("An action row takes the width of its column")
    func actionRowTakesTheWidth() throws {
        let width = try laidOutSize(of: ActionRow("support.with") {}, at: .large).width

        #expect(width == 360, "An action row is `\(width)` points wide in a column of 360.")
    }

    /// Its form with a sign leaves the width and the height to the row of the form it stands in (#696): the system's
    /// row is at least a tap target tall and takes the tap anywhere on it, which `EditorRowsUITests` checks in the
    /// editor.
    @Test("An action row with a sign is as wide as its words, narrower than its column")
    func signedRowFitsItsWords() throws {
        let width = try laidOutSize(of: ActionRow("editor.add.skill", sign: .add) {}, at: .large).width

        #expect(width > 0 && width < 360, "An action row with a sign is `\(width)` points wide in a column of 360.")
    }

    /// The row that removes an entry (#698): the bin, and the system's destructive role, which draws its words and its
    /// symbol in the destructive red; the row that adds takes no role.
    @Test("A sign that removes takes the bin and the role that removes; the sign that adds takes no role")
    func removingSignTakesTheRole() {
        #expect(RowSign.remove.symbol == .delete, "The row that removes shows the bin")
        #expect(RowSign.remove.role == .destructive, "The row that removes takes the system's destructive role")
        #expect(RowSign.add.role == nil, "The row that adds takes no role")
    }

    /// The board draws the row that removes an entry in the middle of its row: its bin and its words stand in the middle
    /// of the column, where the row that adds stays at the leading edge.
    @Test("An action row that removes stands in the middle of its column")
    func removingRowStandsInTheMiddle() throws {
        let row = ActionRow("editor.entry.delete.experience", sign: .remove) {}
        let drawn = try drawnColumns(of: row, at: .large)
        let middle = Double(drawn.lowerBound + drawn.upperBound) / 2
        let message = "The bin and the words of the row that removes span the columns `\(drawn)` of 360: their middle "
            + "is `\(middle)`, not the column's."

        #expect(abs(middle - 180) <= 2, Comment(rawValue: message))
        #expect(drawn.lowerBound > 60, "The row that removes starts drawing at `\(drawn.lowerBound)`, near the edge.")
    }

    /// The chips of the editor (#697): a skill with its level, a short interest and the chip that adds one. Each is a
    /// tap target tall and at least as wide, though its capsule is shorter: its tap target takes the room around it.
    @Test("A chip is a tap target tall and at least as wide, at any text size", arguments: DynamicTypeSize.allCases)
    func chipIsATapTarget(_ textSize: DynamicTypeSize) throws {
        let chips: [(name: String, content: ChipContent)] = [
            (name: "a skill with its level", content: .item("Galenica", level: "editor.choice.none", spokenLevel: nil)),
            (name: "a short interest", content: .item("Go", level: nil, spokenLevel: nil)),
            (name: "the chip that adds", content: .add("editor.chip.add", label: "editor.add.skill")),
        ]
        for chip in chips {
            for menu in [[], Self.chipMenu] {
                let size = try laidOutSize(of: Chip(chip.content, menu: menu) {}, at: textSize)
                let message = "`Chip` (\(chip.name), \(menu.count) menu entries) at `\(textSize)`: `\(size)`; a tap "
                    + "target is at least `\(TapTarget.minimumHeight)` each way."

                #expect(size.height >= TapTarget.minimumHeight && size.width >= TapTarget.minimumHeight,
                        Comment(rawValue: message))
            }
        }
    }

    /// A menu as the editor's chips have it, which makes the chip another control than a chip with none
    private static var chipMenu: [ChipMenuItem] {
        [ChipMenuItem(title: "editor.row.delete", symbol: .delete, role: .destructive) {}]
    }

    /// A chip whose text is longer than its line keeps to the line: its words are cut at their end, on one line.
    @Test("A chip with a long name keeps to one line as wide as its column")
    func longChipKeepsToItsLine() throws {
        for menu in [[], Self.chipMenu] {
            let size = try laidOutSize(of: Chip(Self.longChip, menu: menu) {}, at: .large, width: 200)

            #expect(size.width <= 200, "A long chip is `\(size.width)` points wide in a column of 200.")
            #expect(size.height < 2 * TapTarget.minimumHeight,
                    "A long chip is `\(size.height)` points tall: it wrapped.")
        }
    }

    /// At the accessibility text sizes a cut line would hide most of a name, so the words wrap in their column.
    @Test("A chip with a long name wraps at the accessibility text sizes",
          arguments: DynamicTypeSize.allCases.filter(\.isAccessibilitySize))
    func longChipWrapsAtAccessibilitySizes(_ textSize: DynamicTypeSize) throws {
        let short = ChipContent.item("Go", level: nil, spokenLevel: nil)
        for menu in [[], Self.chipMenu] {
            let line = try laidOutSize(of: Chip(short, menu: menu) {}, at: textSize, width: 300).height
            let size = try laidOutSize(of: Chip(Self.longChip, menu: menu) {}, at: textSize, width: 300)

            #expect(size.width <= 300, "A long chip is `\(size.width)` points wide in a column of 300.")
            #expect(size.height > 2 * line, "A long chip is `\(size.height)` points tall, one line `\(line)`: it is cut.")
        }
    }

    private static let longChip = ChipContent.item(
        String(repeating: "Gestione del magazzino ", count: 6), level: nil, spokenLevel: nil)

    /// The list row with a tile in front (#702), as the runs of the diagnostics and the licences show it
    private static var tiledRow: ListRow {
        ListRow("a", detail: "b", note: nil, status: nil, leading: .tile(Symbol.information, TileColour.azure))
    }

    @Test("A list row with a tile is never under the smallest tap target", arguments: DynamicTypeSize.allCases)
    func tiledListRowIsATapTarget(_ textSize: DynamicTypeSize) throws {
        let height = try laidOutSize(of: Self.tiledRow, at: textSize).height
        let message = "`ListRow` with a tile at `\(textSize)`: `\(height)` points tall; a tap target is at least "
            + "`\(TapTarget.minimumHeight)`."

        #expect(height >= TapTarget.minimumHeight, Comment(rawValue: message))
    }

    /// Beside the texts the tile adds no line; at the accessibility text sizes it stands above them, so that the words
    /// take the whole width, and the row grows by the tile.
    @Test("The tile of a list row stands beside the texts, and above them at the accessibility text sizes")
    func tileStandsAboveTheTextsAtAccessibilitySizes() throws {
        let plain = ListRow("a", detail: "b", note: nil, status: nil)
        let beside = try laidOutSize(of: Self.tiledRow, at: .large).height - laidOutSize(of: plain, at: .large).height
        let above = try laidOutSize(of: Self.tiledRow, at: .accessibility1).height
            - laidOutSize(of: plain, at: .accessibility1).height

        #expect(beside < TileSide.row, "Beside the texts the tile adds `\(beside)` points to the row")
        #expect(above >= TileSide.row, "At an accessibility size the tile adds `\(above)` points to the row")
    }
    #endif
}
