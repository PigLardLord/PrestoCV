#if os(iOS)
import SwiftUI
import Testing
@testable import PrestoCV

/// The value menu that shows its value alone, beside other parts of a row, as the month beside the year of a date (#698):
/// its words stay on one line, as wide as they are, however little room the row leaves it. Its value broke inside its
/// words ("No / mont / h") on an iPhone at the usual text size, where the year field beside it took its width.
@Suite("ValueMenu: the value alone stays on one line, as wide as its words")
@MainActor
struct ValueMenuTests {
    /// The languages of the app: the months are named in the person's own.
    private static let languages = ["en", "de", "es", "es-ES", "fr", "it", "pt", "pt-PT"]
    /// Each choice of the month menu: no month, then the twelve months
    private static let choices: [Int?] = [nil] + (1...12).map { Int?.some($0) }

    private static func shown(_ chosen: Int?) -> String {
        chosen.map { "\($0)" } ?? "none"
    }

    /// The month menu of a date with `chosen` picked (nil: no month), its months named in `language`.
    private func monthMenu(_ chosen: Int?, in language: String) -> some View {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: language)
        let names = calendar.standaloneMonthSymbols
        return ValueMenu("editor.field.month", selection: .constant(chosen), form: .valueAlone) {
            Text("editor.date.noMonth").tag(Int?.none)
            ForEach(1...12, id: \.self) { number in
                Text(verbatim: names[number - 1]).tag(Int?.some(number))
            }
        }
        .environment(\.locale, Locale(identifier: language))
    }

    @Test("A value alone keeps its size in a row that leaves it no room", arguments: [DynamicTypeSize.large, .xxxLarge])
    func valueAloneNeverBreaks(_ textSize: DynamicTypeSize) throws {
        for language in Self.languages {
            for chosen in Self.choices {
                let squeezed = try laidOutSize(of: monthMenu(chosen, in: language), at: textSize, width: 30)
                let free = try laidOutSize(of: monthMenu(chosen, in: language), at: textSize, width: 1000)
                let name = "The month `\(Self.shown(chosen))` in `\(language)` at `\(textSize)`"

                #expect(squeezed.height == free.height,
                        "\(name) is `\(squeezed.height)` points tall in a row of 30, `\(free.height)` with room: it breaks.")
                #expect(squeezed.width == free.width,
                        "\(name) is `\(squeezed.width)` points wide in a row of 30, `\(free.width)` with room.")
            }
        }
    }

    /// The value still fits the column of an iPhone at every text size: at the accessibility sizes, where the date puts
    /// the month and the year under its name, it breaks between its words ("Nessun mese" is 391 points wide on one line
    /// at the largest).
    @Test("A value alone fits the column of an iPhone at every text size", arguments: DynamicTypeSize.allCases)
    func valueAloneFitsTheColumn(_ textSize: DynamicTypeSize) throws {
        for language in Self.languages {
            for chosen in Self.choices {
                let width = try laidOutSize(of: monthMenu(chosen, in: language), at: textSize).width
                let message = "The month `\(Self.shown(chosen))` in `\(language)` at `\(textSize)` is `\(width)` "
                    + "points wide, wider than a column of 360."

                #expect(width <= 360, Comment(rawValue: message))
            }
        }
    }
}

/// The value menu that shows a name and, in grey, the person's own value, in a row of a form (#720): the job the duties
/// go in, whose name can take more than a line. The system's own label then stood against the top of the card, with the
/// value indented under it, and at the largest text it cut both.
@Suite("ValueMenu: a quiet value stands beside its name, or under it when it is long")
@MainActor
struct QuietValueMenuTests {
    /// The name and the value start with the same letter, which leaves the same room at its left.
    private static let name = "Magazzino"
    private nonisolated static let long = "Magazziniera, Logistica Prova · 2017 – oggi"

    @Test("A long value goes under its name, level with it, with the room of any row above and below", arguments: [
        UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge,
    ], [UIUserInterfaceStyle.light, .dark])
    func longValue(_ textSize: UIContentSizeCategory, _ style: UIUserInterfaceStyle) throws {
        let menu = try DrawnRow(of: Self.menu(Self.long), at: textSize, in: style)
        // A row of two lines, which start and end with the same letters as the menu's
        let plain = try DrawnRow(of: Text(verbatim: "\(Self.name)\noggi"), at: textSize, in: style)
        let first = try #require(menu.lines.first)
        let second = try #require(menu.lines.dropFirst().first, "The value is under the name: \(menu)")

        #expect(abs(menu.above - plain.above) <= 1, "Above the name \(menu.above), in a plain row \(plain.above)")
        #expect(abs(menu.below - plain.below) <= 1, "Below the value \(menu.below), in a plain row \(plain.below)")
        #expect(
            abs(first.lowerBound - second.lowerBound) <= 1,
            "The name starts at \(first.lowerBound), the value at \(second.lowerBound)")
    }

    @Test("A short value stands on the line of its name, at the far side", arguments: [
        UIUserInterfaceStyle.light, .dark,
    ])
    func shortValue(_ style: UIUserInterfaceStyle) throws {
        let menu = try DrawnRow(of: Self.menu("Oggi"), at: .large, in: style)
        let plain = try DrawnRow(of: Text(verbatim: Self.name), at: .large, in: style)
        let line = try #require(menu.lines.first), name = try #require(plain.lines.first)

        #expect(menu.lines.count == 1, "The name and the value stand on one line: \(menu)")
        #expect(abs(line.lowerBound - name.lowerBound) <= 1, "The name starts where a row's words do")
        // The room at the far side is the one at the near side, but for the edges of the letter and of the arrows
        let near = line.lowerBound - menu.card.lowerBound, far = menu.card.upperBound - menu.last.upperBound
        #expect(abs(near - far) <= 3, "\(near) at the near side, \(far) at the far side")
    }

    @Test("The arrows stand at the far side, whether the value is beside its name or under it", arguments: [
        UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge,
    ], ["Oggi", long])
    func arrows(_ textSize: UIContentSizeCategory, _ value: String) throws {
        let menu = try DrawnRow(of: Self.menu(value), at: textSize, in: .light)
        // The same arrows, alone at the far side of a row: the symbol has a margin of its own, which grows with the text
        let alone = try DrawnRow(
            of: Image(symbol: .opensMenu).font(.note).frame(maxWidth: .infinity, alignment: .trailing),
            at: textSize, in: .light)

        #expect(
            abs(menu.last.upperBound - alone.last.upperBound) <= 1,
            "The arrows end at \(menu.last.upperBound), at the far side they end at \(alone.last.upperBound)")
        #expect(
            abs(menu.last.lowerBound - alone.last.lowerBound) <= 1,
            "The arrows start at \(menu.last.lowerBound), at the far side they start at \(alone.last.lowerBound)")
    }

    @Test("Voice Control takes the name of the row alone", arguments: ["Oggi", long])
    func voiceControl(_ value: String) async throws {
        try await ScreenInProcess.show(Form { Self.menu(value) }) { screen in
            try await screen.wait(for: Self.name)
            let row = try #require(screen.element(Self.name))
            #expect(row.accessibilityUserInputLabels == [Self.name])
        }
    }

    @Test("VoiceOver reads the row as one button, its name and its value, and a double tap opens the menu",
          .keyboardToItself, arguments: ["Oggi", long])
    func voiceOver(_ value: String) async throws {
        try await ScreenInProcess.show(Form { Self.menu(value) }) { screen in
            let spoken = "\(Self.name), \(value)"
            try await screen.wait(for: spoken)
            #expect(screen.names == [spoken], "The row is one stop")
            let row = try #require(screen.element(spoken))
            #expect(row.accessibilityTraits.contains(.button), "VoiceOver says it is a button")

            // Asked before it opens: the open menu is then what the screen has in front
            let menu = try #require(screen.menuControl(of: row)?.contextMenuInteraction, "The row has a menu")
            #expect(row.accessibilityActivate(), "The row takes the double tap")
            var offered: [String] = []
            try await screen.wait("The menu opens with its choices") {
                menu.updateVisibleMenu { visible in
                    offered = ScreenInProcess.actions(of: visible).map(\.title)
                    return visible
                }
                return offered == [value, "Altro"]
            }
            menu.dismissMenu()
            try await screen.wait("The menu closes") {
                screen.window.rootViewController?.presentedViewController == nil
            }
        }
    }

    @Test("A tap anywhere on the row opens the menu, its margins included", arguments: [
        ScreenShape.phone, .phoneAtTheLargestText, ScreenShape(width: 1024, height: 1366, widthClass: .regular),
    ], ["Oggi", long])
    func wholeRow(_ shape: ScreenShape, _ value: String) async throws {
        try await ScreenInProcess.show(Form { Self.menu(value) }, in: shape) { screen in
            try await screen.wait(for: Self.name)
            let row = try Self.row(of: screen)
            let inside = row.insetBy(dx: 2, dy: 2)

            for point in [
                CGPoint(x: inside.minX, y: row.midY), CGPoint(x: inside.maxX, y: row.midY),
                CGPoint(x: row.midX, y: inside.minY), CGPoint(x: row.midX, y: inside.maxY),
                CGPoint(x: row.midX, y: row.midY),
            ] {
                #expect(Self.opensAMenu(at: point, of: screen), "A tap at \(point) of the row \(row)")
            }
        }
    }

    @Test("In a row it shares, the menu takes the taps on its side margins and none above it")
    func sharedRow() async throws {
        let shared = VStack(spacing: 0) {
            Text(verbatim: "Lingua").frame(height: TapTarget.minimumHeight)
            Self.menu("Oggi", sharesItsRow: true)
        }
        try await ScreenInProcess.show(Form { shared }) { screen in
            try await screen.wait(for: Self.name)
            let row = try Self.row(of: screen)
            let above = screen.frame(of: "Lingua"), menu = above.maxY + TapTarget.minimumHeight / 2

            #expect(!Self.opensAMenu(at: CGPoint(x: above.midX, y: above.maxY - 2), of: screen), "Above the menu")
            #expect(Self.opensAMenu(at: CGPoint(x: row.minX + 2, y: menu), of: screen), "At its near side")
            #expect(Self.opensAMenu(at: CGPoint(x: row.maxX - 2, y: menu), of: screen), "At its far side")
        }
    }

    /// The frame of the only row of the form on `screen`, from edge to edge of its card.
    private static func row(of screen: ScreenInProcess) throws -> CGRect {
        func cells(under view: UIView) -> [UICollectionViewCell] {
            (view as? UICollectionViewCell).map { [$0] } ?? view.subviews.flatMap(cells(under:))
        }
        let shown = cells(under: screen.window).filter { !$0.isHidden && $0.bounds.height >= TapTarget.minimumHeight }
        try #require(shown.count == 1, "The form has one row, and shows \(shown.count)")
        return shown[0].convert(shown[0].bounds, to: nil)
    }

    /// Whether what a finger touches at `point` is the control of a menu.
    private static func opensAMenu(at point: CGPoint, of screen: ScreenInProcess) -> Bool {
        screen.window.hitTest(point, with: nil).flatMap(screen.enclosingControl(of:))?.contextMenuInteraction != nil
    }

    private static func menu(_ value: String, sharesItsRow: Bool = false) -> some View {
        ValueMenu(
            LocalizedStringKey(name), selection: .constant(1), form: .quietValue, sharesItsRow: sharesItsRow
        ) {
            Text(verbatim: value).tag(1)
            Text(verbatim: "Altro").tag(2)
        }
    }
}

/// The only row of a form as it is drawn: how far its words are from the edges of its card, in points.
@MainActor
private struct DrawnRow {
    /// The room between the top of the card and the first line, and between the last line and its bottom
    let above: Int
    let below: Int
    /// The columns the card spans
    let card: ClosedRange<Int>
    /// The columns of what stands last in the row, words or arrows: nothing is drawn right before them
    let last: ClosedRange<Int>
    /// The columns each line spans, from the top, without what stands last: arrows beside two lines would join them
    let lines: [ClosedRange<Int>]

    init(of row: some View, at textSize: UIContentSizeCategory, in style: UIUserInterfaceStyle) throws {
        let window = try Pixels.window(
            showing: Form { row }, size: CGSize(width: 390, height: 1200), in: style)
        defer { window.isHidden = true }
        window.traitOverrides.horizontalSizeClass = .compact
        window.traitOverrides.preferredContentSizeCategory = textSize
        window.layoutIfNeeded()
        let pixels = try Pixels(of: window)

        // The middle column meets the card from its top to its bottom, whatever the words over it
        let middle = pixels.width / 2
        let ground = pixels.lightness(x: 0, y: pixels.height - 1)
        let rows = (0..<pixels.height).filter { abs(pixels.lightness(x: middle, y: $0) - ground) > 0.02 }
        let top = try #require(rows.first, "The card shows"), bottom = try #require(rows.last)
        let columns = (0..<pixels.width).filter {
            abs(pixels.lightness(x: $0, y: (top + bottom) / 2) - ground) > 0.02
        }
        let left = try #require(columns.first), right = try #require(columns.last)
        card = left...right

        // Between the edge of the card and the words, where nothing is drawn
        let fill = pixels.lightness(x: left + 8, y: (top + bottom) / 2)
        let words = (top...bottom).map { y in
            // The round corners show the ground, which is closer to the card's fill than any word is
            (left + 12...right - 12).filter { abs(pixels.lightness(x: $0, y: y) - fill) > 0.2 }
        }
        above = try #require(words.firstIndex { !$0.isEmpty }, "The row shows words")
        below = words.count - 1 - (words.lastIndex { !$0.isEmpty } ?? 0)
        let drawn = Set(words.joined())
        let end = try #require(drawn.max())
        var start = end
        while drawn.contains(start - 1) { start -= 1 }
        last = start...end
        var lines: [ClosedRange<Int>] = []
        var goesOn = false
        for row in words.map({ $0.filter { $0 < start } }) {
            if let first = row.first, let last = row.last {
                if goesOn, let line = lines.popLast() {
                    lines.append(min(line.lowerBound, first)...max(line.upperBound, last))
                } else {
                    lines.append(first...last)
                }
            }
            goesOn = !row.isEmpty
        }
        self.lines = lines
    }
}
#endif
