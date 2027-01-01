internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The identity of a ready line in the list, the same through every change.
public struct ReadyLineID: Hashable, Sendable {
    let line: LineID
}

/// A ready line as its row shows it.
public struct ReadyLineRow: Hashable, Sendable, Identifiable {
    /// Where the line goes in the CV.
    public enum Place: Hashable, Sendable {
        case summary
        case job(RowID)
        case skills
    }

    public enum Standing: Hashable, Sendable {
        /// It is offered, and not in the CV.
        case offered
        /// The person chose it, and it waits for their value in a gap.
        case waitsForValue
        case inTheCV
    }

    /// What the line says of the person: it holds their answers, or it is typical of the trade.
    public enum Basis: Hashable, Sendable {
        case yourAnswers
        case typicalOfTheTrade
    }

    public enum Piece: Hashable, Sendable {
        case text(String)
        /// The person's value in the slot `token`, and the words it prints as, such as "4" and "4 anni".
        case answer(token: String, value: String, printed: String)
        /// A value is missing in the slot `token`; `noun` follows it when it is a number, as "anni" does.
        case gap(token: String, noun: String?)
    }

    /// Where the bank has a line from, for the words under it.
    public struct Source: Hashable, Sendable {
        /// Whose words the line is, each with its own credit.
        public enum Origin: Hashable, Sendable, CaseIterable {
            case esco, onet, rome, noc, nationalCareers, prestoCV
        }

        public let origin: Origin
        /// Whether the line was written for the bank, or comes from a public database as it is.
        public let isCurated: Bool
        public let isMachineTranslated: Bool
    }

    public let id: ReadyLineID
    public let place: Place
    public let standing: Standing
    public let basis: Basis
    /// Where the bank has the line from; nil for a line in the CV that is offered no more.
    public let source: Source?
    /// The line in pieces, in order; a line in the CV is one piece, its text there.
    public let pieces: [Piece]

    /// Whether a value of the person is missing, so that the line cannot enter the CV yet.
    public var hasGap: Bool { pieces.contains { if case .gap = $0 { true } else { false } } }
}

/// The numbers of the card of the ready lines.
public struct ReadyLinesCount: Hashable, Sendable {
    /// The lines of the list, those in the CV included.
    public let offered: Int
    public let inTheCV: Int
    /// The lines the person chose that wait for a value.
    public let waiting: Int
}

/// What the page of the ready lines shows.
public enum ReadyLinesStatus: Hashable, Sendable {
    /// The lines are being read.
    case loading
    /// The bank has no lines for the person's trade.
    case none
    /// The person is asked whether they hold a qualification, by its token, which the law asks for their trade.
    case asksQualification(String, trade: String)
    case lines(ReadyLinesHeading)
}

/// What the page says of its lines.
public struct ReadyLinesHeading: Hashable, Sendable {
    /// The trade the lines are of: the person's, or a close one when they lack the qualification of their own.
    public let trade: String
    public let isCloseTrade: Bool
    /// Whether the CV is in another language than the lines: none is offered, and those of the CV are listed.
    public let isInAnotherLanguage: Bool
    /// The qualifications that may be asked too, by their tokens: a yes can offer more lines.
    public let unanswered: [String]
    /// Whether the trade has duties that wait for the CV's first job.
    public let needsAJob: Bool
}

/// What the person answered on a qualification of their trade, here or in the coach (#720).
public struct ReadyLinesAnswer: Hashable, Sendable, Identifiable {
    /// The qualification's token.
    public let id: String
    public let holds: Bool
    /// Whether the law asks it for the trade itself, and not only for some of its lines.
    public let isRequired: Bool
    /// How many lines in the CV ask for this qualification, which the person said they lack.
    public let toCheck: Int
    /// The skill of the CV, as it is written there, that names this qualification, which the person said they lack.
    public let skillToCheck: String?

    /// The catalogue's key of the question, the coach's own.
    public var question: String { Self.question(on: id) }

    static func question(on qualification: String) -> String { "coach.flag." + qualification }
}

extension QualificationAnswer {
    /// The first skill of `content` that is the bank's name for a qualification the person lacks, as the CV has it: in
    /// any case, and with no spaces around it. One the person reworded is not known to be it.
    func skillToCheck(in content: EditorContent) -> String? {
        guard !holds, let name = name?.trimmed.lowercased() else { return nil }
        return content.skills.lazy.map(\.name.trimmed).first { $0.lowercased() == name }
    }
}

/// The last change of a line, which can be undone.
public enum ReadyLineChange: Hashable, Sendable {
    case ticked, unticked, removed, edited
    /// A line with a gap was chosen, and waits for its value.
    case chosen
    /// A value was written in a gap, or taken out of it.
    case filled
    /// A no to a qualification let go of this many lines that waited.
    case letGo(Int)
}

/// Why a change of a line was refused; nothing changed.
public struct ReadyLineProblem: Hashable, Sendable {
    public enum Code: Hashable, Sendable {
        /// The person's words are blank.
        case blank
        /// The words, or the text they would join, are too long for a CV.
        case tooLong
        /// The line is in the CV: it is unticked first.
        case inTheCV
        /// The line is not there any more as it was.
        case gone
    }

    public let line: ReadyLineID
    public let code: Code
}

extension ReadyLineRow {
    /// The row of `line`; nil when it is removed, or its job is not in the form.
    init?(_ line: ReadyLine, source: ReadyLineSource?, jobRow: (EntryID) -> RowID?) {
        let proposal = line.proposal
        switch proposal.place {
        case .summary: place = .summary
        case .experience(let id):
            guard let row = jobRow(id) else { return nil }
            place = .job(row)
        case .skills: place = .skills
        }
        switch line.standing {
        case .offered, .waiting:
            standing = line.standing == .waiting ? .waitsForValue : .offered
            pieces = proposal.pieces.map(Piece.init)
        case .taken(let text):
            standing = .inTheCV
            pieces = [.text(text)]
        case .removed: return nil
        }
        id = ReadyLineID(line: proposal.line.id)
        self.source = source.map(Source.init)
        basis = switch proposal.label {
        case .fromAnswers: .yourAnswers
        case .typicalOfTheTrade: .typicalOfTheTrade
        }
    }
}

private extension ReadyLineRow.Source {
    init(_ source: ReadyLineSource) {
        let origin: Origin = switch source.origin {
        case .esco: .esco
        case .onet: .onet
        case .rome: .rome
        case .noc: .noc
        case .nationalCareers: .nationalCareers
        case .prestoCV: .prestoCV
        }
        self.init(origin: origin, isCurated: source.isCurated, isMachineTranslated: source.isMachineTranslated)
    }
}

private extension ReadyLineRow.Piece {
    init(_ piece: ProposalPiece) {
        switch piece {
        case .text(let words): self = .text(words)
        case .answer(let slot, let value):
            self = .answer(token: slot.token, value: value, printed: piece.printed ?? value)
        case .gap(.plain(let token)): self = .gap(token: token, noun: nil)
        case .gap(.counted(let token, _, let other)): self = .gap(token: token, noun: other)
        }
    }
}

extension ReadyLinesCount {
    init(_ counts: ReadyLineCounts) {
        self.init(offered: counts.offered, inTheCV: counts.taken, waiting: counts.waiting)
    }
}

extension ReadyLineProblem.Code {
    init(_ error: ProposalError) {
        switch error {
        case .emptyText: self = .blank
        case .answerTooLong, .lineTooLong: self = .tooLong
        case .confirmed: self = .inTheCV
        case .gapEmpty, .unknownLine, .removed, .unknownSlot, .placeMissing: self = .gone
        }
    }
}
