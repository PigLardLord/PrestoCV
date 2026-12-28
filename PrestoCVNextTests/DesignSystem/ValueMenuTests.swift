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
#endif
