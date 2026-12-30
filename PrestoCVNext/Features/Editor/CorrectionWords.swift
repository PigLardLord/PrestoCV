import PrestoCVPresentation
import SwiftUI

// The words of the corrections (#993): the view model gives codes, numbers and the person's words, and only the view
// turns them into sentences (R13).

extension CorrectionsCard {
    var title: LocalizedStringResource {
        switch self {
        case .corrections(let count), .both(let count, _): Self.proposed(count)
        case .cutOffs(let count): Self.unfinished(count)
        }
    }

    /// The sentences that seem cut off, when there are corrections too.
    var line: LocalizedStringResource? {
        switch self {
        case .corrections, .cutOffs: nil
        case .both(_, 1): "corrections.card.andCutOff"
        case .both(_, let cutOffs): "corrections.card.andCutOffs \(cutOffs)"
        }
    }

    static func proposed(_ count: Int) -> LocalizedStringResource { "corrections.card.title \(count)" }

    static func unfinished(_ count: Int) -> LocalizedStringResource { "corrections.card.cutOff \(count)" }
}

extension CorrectionsBarLine {
    var words: LocalizedStringResource {
        switch self {
        case .saving(let status): status.words
        case .status(let status): status.words
        }
    }

    var isBrief: Bool {
        switch self {
        case .saving(let status): status.isBrief
        case .status: true
        }
    }

    /// The mark in front of the words: that of a save. What is left to decide has none, as in the page of the phrases.
    var mark: SaveStatusTitle.Mark? {
        switch self {
        case .saving(let status): status.progress?.mark
        case .status: nil
        }
    }
}

extension CorrectionsStatus {
    var words: LocalizedStringResource {
        switch self {
        case .checking: "corrections.checking"
        case .toDecide(let count): "corrections.toDecide \(count)"
        case .allDecided: "corrections.allDecided"
        case .nothing: "corrections.nothing"
        }
    }
}

extension CorrectionProblem {
    /// Nil for blank words, which the button never sends.
    var words: LocalizedStringResource? {
        switch self {
        case .textChanged: "corrections.problem.textChanged"
        case .noRoom: "list.status.tooLarge"
        case .emptyText: nil
        }
    }
}

extension CorrectionItem.Place {
    /// The section, then the entry's name: "Experience · Venn Build".
    var words: String {
        switch self {
        case .summary: String(localized: EditorFormSection.summary.title)
        case .entry(let section, let name): String(localized: EditorFormSection(section).title) + " · " + name.words
        }
    }
}

extension CorrectionDecision.Kind {
    var words: LocalizedStringResource {
        switch self {
        case .used: "corrections.decided.used"
        case .edited: "corrections.decided.edited"
        case .kept, .leftAsItIs: "corrections.decided.kept"
        case .completed: "corrections.decided.completed"
        }
    }
}

extension TextCorrection {
    /// What VoiceOver reads for the corrected text: a sentence for each change, since two spellings can sound alike,
    /// then the text.
    var spoken: String {
        (changes.flatMap(\.kinds).map { String(localized: $0.words) } + [text]).joined(separator: ". ")
    }
}

private extension WordChange.Kind {
    var words: LocalizedStringResource {
        switch self {
        case .accent(let word): "corrections.change.accent \(word)"
        case .capital(let word): "corrections.change.capital \(word)"
        case .small(let word): "corrections.change.small \(word)"
        case .commaAdded(let word): "corrections.change.commaAdded \(word)"
        case .commaRemoved(let word): "corrections.change.commaRemoved \(word)"
        case .fullStopAdded(let word): "corrections.change.fullStopAdded \(word)"
        case .punctuation(let word): "corrections.change.punctuation \(word)"
        case .becomes(let written, let proposed): "corrections.change.becomes \(written) \(proposed)"
        case .added(let words): "corrections.change.added \(words)"
        case .removed(let words): "corrections.change.removed \(words)"
        }
    }
}
