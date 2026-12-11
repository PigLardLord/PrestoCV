import SwiftUI
import Testing
@testable import PrestoCV

/// No two tones show the same symbol, so a tone never differs from another by colour alone. The check on Linux reads
/// the text of two switches (`var symbol: Symbol` in `Tone.swift`, `name` in `Symbols.swift`); this test asks the code
/// what each tone shows, so nothing written beside the switches hides a pair.
@Suite("Tones: no two tones show the same symbol")
@MainActor
struct ToneTests {
    /// The pairs of tones that still show one symbol, each with the issue that will part them. The list only shrinks.
    /// The entry `{ PrestoCVNext/DesignSystem/Tone.swift, tone, 1, 702 }` of docs/design/look-pending.json records the
    /// same fact for the check on Linux: two records of one fact. Neither file reads the other, and each fails in its
    /// own place when the pair parts.
    private static let pending: [(first: Tone, second: Tone, issue: Int)] = [
        (first: .problem, second: .caution, issue: 702),
    ]

    /// Whether the pair of two tones is in `pending`, in either order.
    private static func isPending(_ a: Tone, _ b: Tone) -> Bool {
        pending.contains { ($0.first == a && $0.second == b) || ($0.first == b && $0.second == a) }
    }

    @Test("Every two tones show different symbols, but for the pairs an issue will part")
    func everyTwoTonesDiffer() {
        let tones = Tone.allCases
        for (index, a) in tones.enumerated() {
            for b in tones.dropFirst(index + 1) {
                let name = a.symbol.name
                let shared = name == b.symbol.name
                let pending = Self.isPending(a, b)
                let same = "`Tone.\(a)` and `Tone.\(b)` show the same symbol, `\(name)`. A tone must not differ from "
                    + "another by colour alone: give one of them its own symbol in `Tone.symbol`."
                let parted = "`Tone.\(a)` and `Tone.\(b)` no longer show the same symbol: remove the pair from "
                    + "`pending` in `ToneTests`, and its entry from docs/design/look-pending.json."

                #expect(!shared || pending, Comment(rawValue: same))
                #expect(shared || !pending, Comment(rawValue: parted))
            }
        }
    }

    @Test("The test walks the tones: Tone has at least 3 of them")
    func walksTheTones() {
        #expect(Tone.allCases.count >= 3, "Only \(Tone.allCases.count) tones")
    }
}
