import SwiftUI
import Testing
@testable import PrestoCV

/// The rows and buttons of the design system that take a tap (#729, HIG: Buttons, Layout): each is at least as tall as
/// the smallest tap target at every text size, the button laid over content is as wide too, and an action row takes
/// the width of its column. `PageLinkRow` is not here: the system's list gives it its row, and a renderer cannot lay
/// out a list.
@Suite("Tappable rows: never under the smallest tap target, at any text size")
@MainActor
struct TappableRowTests {

    #if os(iOS)
    /// The pieces measured, each with the name the failure shows: the rows of each kind, a value menu in each of its
    /// forms, and the button laid over content.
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
            (name: "OverlayIconButton", view: AnyView(Self.overlay)),
        ]
        let menus = ValueMenuForm.allCases.map { form -> (name: String, view: AnyView) in
            let menu = ValueMenu("editor.field.level", selection: .constant(1), form: form) {
                Text(verbatim: "1").tag(1)
            }
            return (name: "ValueMenu \(form)", view: AnyView(menu))
        }
        return rows + menus
    }

    /// The button laid over content, as the corner of the PDF's pages shows it
    private static var overlay: OverlayIconButton {
        OverlayIconButton(.expand, label: "export.preview.open \(2)") {}
    }

    /// The size the view takes in a column as wide as an iPhone's, at the text size given, as its parent sees it.
    private func size(of view: AnyView, at size: DynamicTypeSize) throws -> CGSize {
        let renderer = ImageRenderer(content: view.dynamicTypeSize(size))
        renderer.proposedSize = ProposedViewSize(width: 360, height: nil)
        var laidOut: CGSize?
        renderer.render { size, _ in laidOut = size }
        return try #require(laidOut, "The renderer laid the piece out")
    }

    @Test("A row or a button that takes a tap is never under the smallest tap target",
          arguments: DynamicTypeSize.allCases)
    func neverUnderTheTapTarget(_ textSize: DynamicTypeSize) throws {
        for piece in try pieces() {
            let height = try size(of: piece.view, at: textSize).height
            let message = "`\(piece.name)` at `\(textSize)`: `\(height)` points tall; a tap target is at least "
                + "`\(TapTarget.minimumHeight)`."

            #expect(height >= TapTarget.minimumHeight, Comment(rawValue: message))
        }
    }

    @Test("The button laid over content is as wide as the smallest tap target", arguments: DynamicTypeSize.allCases)
    func overlayButtonIsWideEnough(_ textSize: DynamicTypeSize) throws {
        let width = try size(of: AnyView(Self.overlay), at: textSize).width
        let message = "`OverlayIconButton` at `\(textSize)`: `\(width)` points wide; a tap target is at least "
            + "`\(TapTarget.minimumHeight)`."

        #expect(width >= TapTarget.minimumHeight, Comment(rawValue: message))
    }

    @Test("An action row takes the width of its column")
    func actionRowTakesTheWidth() throws {
        let width = try size(of: AnyView(ActionRow("support.with") {}), at: .large).width

        #expect(width == 360, "An action row is `\(width)` points wide in a column of 360.")
    }
    #endif
}
