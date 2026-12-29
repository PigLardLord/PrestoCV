import CVDrafting
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs

/// Corrects the texts of a CV with the use case of the drafting package (`CorrectOwnWords`), which holds the model, the
/// time limit of each text and the check of what comes back (ADR 0047).
public struct OwnTextCorrectionWorkflow: OwnTextCorrecting {
    private let correct: CorrectOwnWords
    private let market: Market?

    /// - Parameter market: The market of the coach's session: the language of a CV that says none. With none
    ///   either, such a CV has no corrections.
    public init(correct: CorrectOwnWords, market: Market?) {
        self.correct = correct
        self.market = market
    }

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
        case .added: [.added(change.proposed)]
        case .removed: [.removed(change.written)]
        case .changed: Self.kinds(from: change.written, to: change.proposed)
        }
        self.init(kinds: kinds, marks: change.marks)
    }

    /// How one word became another: the changes that have a name, or that it became the other when one has none.
    private static func kinds(from written: String, to proposed: String) -> [Kind] {
        let (old, oldEnd) = parts(of: written), (new, newEnd) = parts(of: proposed)
        let other = [Kind.becomes(written: written, proposed: proposed)]
        guard old.count == new.count, !old.contains(where: \.isWhitespace) else { return other }
        var kinds: [Kind] = []
        for (index, (before, after)) in zip(old, new).enumerated() where before != after {
            var letter = before
            if index == 0, before.isLowercase, after.isUppercase, let capital = before.uppercased().first {
                letter = capital
                kinds.append(.capital)
            }
            guard letter != after else { continue }
            guard hasAccent(after, over: letter) else { return other }
            if !kinds.contains(.accentAdded) { kinds.append(.accentAdded) }
        }
        switch (oldEnd, newEnd) {
        case let (before, after) where before == after: break
        case ("", "."): kinds.append(.fullStopAdded)
        case ("", ","): kinds.append(.commaAdded)
        default: return other
        }
        return kinds.isEmpty ? other : kinds
    }

    /// A word and the punctuation after it.
    private static func parts(of word: String) -> (word: [Character], end: String) {
        let end = word.reversed().prefix { ".,;:!?…".contains($0) }
        return (Array(word.dropLast(end.count)), String(end.reversed()))
    }

    /// Whether `accented` is `letter` with an accent: a letter equals itself followed by its combining mark.
    private static func hasAccent(_ accented: Character, over letter: Character) -> Bool {
        ["\u{300}", "\u{301}", "\u{302}", "\u{303}", "\u{308}", "\u{327}"].contains { mark in
            String(letter) + mark == String(accented)
        }
    }
}
