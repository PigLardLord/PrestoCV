import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// The ready lines of the bank for one person, as proposals for their CV (#720): what `offer(to:seed:knowing:)`
/// chooses, each line with its id, its source, its file's hash and its place. A line is offered only with gaps the app
/// knows how to ask for, and a qualification is asked only when the app has its question (`TokenKinds`): one it does
/// not know is one the person does not hold.
public struct ReadyLinesWorkflow: ReadyLinesOffering {
    private let bank: any PhraseBankReading
    private let market: Market?
    private let answers: TradeAnswers
    private let refused: Set<String>
    private let kinds: TokenKinds

    /// - Parameters:
    ///   - market: The market of the coach's session; with none, when no market speaks the CV's language, there are no
    ///     lines to offer.
    ///   - answers: The person's trade, and what they told the coach; its flags are the qualifications they hold.
    ///   - refused: The qualifications they said they do not hold.
    public init(bank: any PhraseBankReading, market: Market?, answers: TradeAnswers, refused: Set<String>,
                kinds: TokenKinds) {
        self.bank = bank
        self.market = market
        self.answers = answers
        self.refused = refused
        self.kinds = kinds
    }

    @concurrent public func offer(
        for cv: CVID, job: EntryID?, qualifications: [String: Bool]
    ) async -> ReadyLinesOffer {
        guard let market else { return .none }
        let named = await bank.files(of: market)
        let files = named.map(\.file)
        let yes = Set(qualifications.filter(\.value).keys), no = Set(qualifications.filter { !$0.value }.keys)
        let held = answers.flags.union(yes).subtracting(no)
        let gaps = Set(GenericSlot.allCases.map(\.rawValue)).union(kinds.slots.keys)
        guard let offer = files.offer(to: answers.holding(held), seed: cv.raw.uuidString, knowing: gaps),
              let picked = files.flatMap(\.trades).first(where: { $0.id == answers.trade }) else { return .none }
        let answered = held.union(refused).union(no)
        func isToAsk(_ qualification: String) -> Bool {
            !answered.contains(qualification) && kinds.flags[qualification] == .legalQualification
        }
        if let missing = offer.missing, isToAsk(missing) {
            return .asks(qualification: missing, trade: picked.names.title(for: answers.gender))
        }
        let hashes = Dictionary(named.map { ($0.file.part, $0.hash) }, uniquingKeysWith: { first, _ in first })
        var lines: [LineProposal] = [], sources: [LineID: ReadyLineSource] = [:]
        for line in offer.lines {
            guard let file = hashes[line.part], let place = Self.place(of: line, job: job),
                  let proposal = Self.proposal(of: line, from: file, at: place) else { continue }
            lines.append(proposal)
            sources[proposal.line.id] = ReadyLineSource(line)
        }
        // What the person would be offered with the qualifications they lack; every one of a trade they may not do
        let lacking = picked.qualifications.filter { offer.missing != nil || !isToAsk($0) }
        let withAll = files.offer(to: answers.holding(held.union(lacking)), seed: cv.raw.uuidString, knowing: gaps)
        let offered = Set(offer.lines.map(\.line.id))
        let reserved = (withAll?.lines ?? []).map(\.line.id).filter { !offered.contains($0) }
        return .lines(OfferedLines(
            trade: offer.trade.names.title(for: answers.gender), missing: offer.missing,
            unanswered: offer.trade.qualifications.filter(isToAsk), lines: lines, sources: sources,
            dutiesWithoutAJob: job == nil ? offer.lines.filter { $0.line.section == .duty }.count : 0,
            reserved: Set(reserved.compactMap(LineID.init))))
    }

    /// Where the line goes; nil for a duty when there is no job to put it in.
    private static func place(of offered: OfferedLine, job: EntryID?) -> ProposalPlace? {
        switch offered.line.section {
        case .profile: .summary
        case .duty: job.map(ProposalPlace.experience)
        case .skill: .skills
        }
    }

    /// The line as a proposal; the bank's reader refuses every line that would give none.
    private static func proposal(
        of offered: OfferedLine, from file: FormHash, at place: ProposalPlace
    ) -> LineProposal? {
        guard let id = LineID(offered.line.id), let line = TradeLine(id: id, source: offered.line.source)
        else { return nil }
        let pieces = offered.filled.pieces.compactMap(piece)
        let holdsAnswer = pieces.contains { if case .answer = $0 { true } else { false } }
        return LineProposal(line: line, form: file, place: place, pieces: pieces,
                            label: holdsAnswer ? .fromAnswers : .typicalOfTheTrade)
    }

    /// The piece as a proposal has it; nil for words that are empty.
    private static func piece(_ piece: FilledLine.Piece) -> ProposalPiece? {
        switch piece {
        case .text(let words): words.isEmpty ? nil : .text(words)
        case .answer(let slot, let value): .answer(self.slot(slot), value)
        case .gap(let slot): .gap(self.slot(slot))
        }
    }

    private static func slot(_ slot: FilledLine.Slot) -> LineSlot {
        switch slot {
        case .plain(let token): .plain(token)
        case .counted(let token, let one, let other): .counted(token, one: one, other: other)
        }
    }
}

private extension ReadyLineSource {
    init(_ offered: OfferedLine) {
        let origin: Origin = switch offered.line.origin {
        case .esco: .esco
        case .onet: .onet
        case .rome: .rome
        case .noc: .noc
        case .nationalCareers: .nationalCareers
        case .prestoCV: .prestoCV
        }
        self.init(origin: origin, isCurated: offered.part == .curated, isMachineTranslated: offered.line.machine)
    }
}

private extension TradeAnswers {
    func holding(_ flags: Set<String>) -> TradeAnswers {
        TradeAnswers(trade: trade, gender: gender, band: band, slots: slots, flags: flags, roles: roles,
                     employerTypes: employerTypes, goals: goals, qualities: qualities)
    }
}
