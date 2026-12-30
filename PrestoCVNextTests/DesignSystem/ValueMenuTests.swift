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
    private static let languages = ["en", "de", "es", "fr", "it", "pt"]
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
        let near = line.lowerBound - menu.card.lowerBound, far = menu.card.upperBound - line.upperBound
        #expect(abs(near - far) <= 3, "\(near) at the near side, \(far) at the far side")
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

    private static func menu(_ value: String) -> some View {
        ValueMenu(LocalizedStringKey(name), selection: .constant(1), form: .quietValue) {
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
    /// The columns each line of words spans, from the top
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
        var lines: [ClosedRange<Int>] = []
        var goesOn = false
        for row in words {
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
