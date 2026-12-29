import CVDrafting
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs

/// Corrects the texts of a CV with the use case of the drafting package (`CorrectOwnWords`), which holds the model, the
/// time limit of each text and the check of what comes back (ADR 0047).
public struct OwnTextCorrectionWorkflow: OwnTextCorrecting {
    private let correct: CorrectOwnWords
    private let market: Market?
    private let offered: @Sendable () async -> Bool

    /// - Parameters:
    ///   - market: The market of the coach's session: the language of a CV that says none. With none either, such a CV
    ///     has no corrections.
    ///   - offered: Whether this install has the corrections: the composition's gate.
    public init(correct: CorrectOwnWords, market: Market?, offered: @escaping @Sendable () async -> Bool) {
        self.correct = correct
        self.market = market
        self.offered = offered
    }

    @concurrent public func isOffered() async -> Bool { await offered() }

    public func isCutOff(_ text: String, in language: DocumentLanguage?) -> Bool {
        CorrectionLanguage(of: language, in: market).map { CutOffText.isCutOff(text, in: $0) } ?? false
    }

    public func correctionLanguage(for language: DocumentLanguage?) -> DocumentLanguage? {
        CorrectionLanguage(of: language, in: market).flatMap { DocumentLanguage($0.rawValue) }
    }

    @concurrent public func correction(
        of text: String, in language: DocumentLanguage?, isEndMeant: Bool
    ) async throws(CancellationError) -> CorrectionAnswer {
        guard let language = CorrectionLanguage(of: language, in: market) else { return .nothing }
        let outcome: CorrectionOutcome
        do {
            outcome = try await correct.correct(CorrectionRequest(text: text, language: language),
                                                isEndMeant: isEndMeant)
        } catch {
            // The use case throws nothing else
            throw CancellationError()
        }
        switch outcome {
        // A text of the CV's is one line: a correction on two would be two texts
        case .proposal(let proposal) where proposal.contains(where: \.isNewline): return .failed
        case .proposal(let proposal): return .proposal(await correction(from: text, to: proposal))
        case .unchanged, .cutOff: return .nothing
        case .unavailable: return .unavailable
        case .failed: return .failed
        }
    }

    @concurrent public func correction(from written: String, to proposal: String) async -> TextCorrection {
        TextCorrection(text: proposal, changes: TextChange.changes(from: written, to: proposal).map(WordChange.init))
    }
}

extension CorrectionLanguage {
    /// The language of the corrections for a CV in `language`, whatever its region; that of `market` when the CV says
    /// none. Nil for a language with no corrections, and with neither.
    init?(of language: DocumentLanguage?, in market: Market?) {
        guard let tag = language?.tag ?? market?.rawValue else { return nil }
        self.init(rawValue: tag.prefix { $0 != "-" }.lowercased())
    }
}

extension WordChange {
    init(_ change: TextChange) {
        let kinds: [Kind] = switch change.kind {
        case .added: [.added(Affixed(change.proposed).shown)]
        case .removed: [.removed(Affixed(change.written).shown)]
        case .changed: Self.kinds(from: Affixed(change.written), to: Affixed(change.proposed))
        }
        self.init(kinds: kinds, marks: change.marks)
    }

    /// How a word became another: what changed in its letters, then what changed in the punctuation beside it.
    private static func kinds(from old: Affixed, to new: Affixed) -> [Kind] {
        let letters = letters(from: old.word, to: new.word)
        if old.start == new.start, old.end == new.end { return [letters ?? other(old, new)] }
        let punctuation: Kind = switch (old.end, new.end) {
        case _ where new.word.isEmpty: other(old, new)
        case _ where old.start != new.start: .punctuation(new.word)
        case ("", ","): .commaAdded(after: new.word)
        case (",", ""): .commaRemoved(after: new.word)
        case ("", "."): .fullStopAdded(after: new.word)
        default: .punctuation(new.word)
        }
        return (letters.map { [$0] } ?? []) + [punctuation]
    }

    /// What changed in the letters; nil when they are the same.
    private static func letters(from old: String, to new: String) -> Kind? {
        if old == new { return nil }
        if String(old.map(withoutAccent)) == String(new.map(withoutAccent)) { return .accent(new) }
        if old.lowercased() == new.lowercased() {
            let changed = zip(old, new).first { $0 != $1 }?.1
            return changed?.isUppercase == true ? .capital(new) : .small(new)
        }
        return .becomes(written: old, proposed: new)
    }

    private static func other(_ old: Affixed, _ new: Affixed) -> Kind {
        .becomes(written: old.whole, proposed: new.whole)
    }

    /// A letter without its accent. The umlauts of German and the ñ of Spanish are other letters, not accents.
    private static func withoutAccent(_ letter: Character) -> Character { plain[letter] ?? letter }

    private static let plain: [Character: Character] = {
        let accents = ["\u{300}": "aeiou", "\u{301}": "aeiou", "\u{302}": "aeiou", "\u{303}": "ao", "\u{308}": "ei",
                       "\u{327}": "c"]
        var plain: [Character: Character] = [:]
        for (accent, letters) in accents {
            for letter in letters + letters.uppercased() { plain[Character(String(letter) + accent)] = letter }
        }
        return plain
    }()

    /// A word, or a few, with the punctuation at its ends apart.
    private struct Affixed {
        let whole: String
        let start: String
        let word: String
        let end: String

        /// The word as VoiceOver reads it; the marks themselves when there is nothing else.
        var shown: String { word.isEmpty ? whole : word }

        init(_ text: String) {
            func isMark(_ character: Character) -> Bool { ".,;:!?…\"«»“”„()–—-".contains(character) }
            whole = text
            let rest = text.drop(while: isMark)
            start = String(text.prefix(text.count - rest.count))
            let marks = rest.reversed().prefix(while: isMark).count
            word = String(rest.dropLast(marks))
            end = String(rest.suffix(marks))
        }
    }
}
