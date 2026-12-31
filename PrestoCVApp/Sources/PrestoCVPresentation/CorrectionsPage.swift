internal import PrestoCVDomain

/// The card of the corrections in the editor: how many there are to decide.
public enum CorrectionsCard: Hashable, Sendable {
    case corrections(Int)
    /// With the sentences that seem cut off, which are no corrections.
    case both(corrections: Int, cutOffs: Int)
    case cutOffs(Int)

    /// Nil when nothing waits for the person.
    init?(_ counts: CorrectionCounts) {
        switch (counts.corrections, counts.cutOffs) {
        case (0, 0): return nil
        case (0, let cutOffs): self = .cutOffs(cutOffs)
        case (let corrections, 0): self = .corrections(corrections)
        case (let corrections, let cutOffs): self = .both(corrections: corrections, cutOffs: cutOffs)
        }
    }
}

/// What the page says under its title, or how its save goes while it is not done.
public enum CorrectionsBarLine: Hashable, Sendable {
    case saving(SaveStatus)
    case status(CorrectionsStatus)
}

/// What the page has under its title.
public enum CorrectionsContent: Hashable, Sendable {
    /// Nothing found yet, and texts still to look at.
    case checking
    case nothing
    /// The cards; with no one left to decide on a later visit, the page says that everything was decided.
    case cards(saysAllDecided: Bool)
}

/// When the texts are looked at: the CV opened, the language they are corrected in changed, or a page over its form
/// came or went, so that a text just typed is never read at each letter.
public struct CorrectionsOccasion: Hashable, Sendable {
    let isOpen: Bool
    let pages: [EditorPage]
    /// The one of the corrections for the language the CV keeps; not the one its words tell, which is read on the
    /// occasion and would start another.
    let language: DocumentLanguage?
}

extension CorrectionsViewModel {
    /// The card in the editor; nil while nothing waits, and once the person closed it.
    public var card: CorrectionsCard? { isCardClosed ? nil : CorrectionsCard(counts) }

    /// Whether the editor's menu leads to the page: once something was found or decided, also after the card has gone.
    public var isInTheMenu: Bool { hasCards }

    public var barLine: CorrectionsBarLine {
        editor.saveStatus == .saved ? .status(status) : .saving(editor.saveStatus)
    }

    public var content: CorrectionsContent {
        if hasCards { return .cards(saysAllDecided: items.isEmpty && status == .allDecided) }
        return status == .checking ? .checking : .nothing
    }

    /// Whether the page says what a correction changes and who proposes it: with sentences that seem cut off alone,
    /// which code finds, neither would be true. While texts are still read it does, so that the first correction moves
    /// no card under a finger.
    public var explainsCorrections: Bool {
        mayStillPropose || (items + alreadyDecided).contains(where: \.standing.isOfACorrection)
    }

    public var occasion: CorrectionsOccasion {
        CorrectionsOccasion(isOpen: editor.shownCV != nil, pages: editor.pages,
                            language: correcting.correctionLanguage(for: editor.held?.language))
    }

    /// Why the last action on this card changed nothing; nil on any other card.
    public func problem(on item: CorrectionItem) -> CorrectionProblem? { item.id == problemItem ? problem : nil }

    /// Opens the page, from the card, the menu or the export's notice, at a new visit.
    public func open() {
        startVisit()
        editor.openCorrections()
    }

    private var hasCards: Bool { !items.isEmpty || !alreadyDecided.isEmpty }
}

extension CorrectionItem.Standing {
    /// Whether a correction was proposed on the text, not only that its sentence seems cut off.
    fileprivate var isOfACorrection: Bool {
        switch self {
        case .cutOff: false
        case .proposed: true
        case .decided(let decision):
            switch decision.kind {
            case .used, .edited, .kept: true
            case .leftAsItIs, .completed: false
            }
        }
    }
}
