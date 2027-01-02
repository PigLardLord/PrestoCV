import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// The ready lines of the bank for a CV made with the coach (#720): what `offer(to:seed:knowing:)` chooses for the
/// trade and the answers kept beside the CV. The skills are proposals for the CV, each with its id, its source and its
/// file's hash; the phrases of the profile and of the duties are examples to copy (ADR 0053), only those written for
/// the bank and with no gap. A CV with nothing beside it has none: one made by hand or imported, or of a
/// trade the person wrote in their own words. A line is offered only with gaps the app knows how to ask for, and a
/// qualification is asked only when the app has its question (`TokenKinds`): what needs one it does not know is not
/// offered, and nothing says that the person lacks it. A CV in another language than its market's is offered nothing
/// new: the lines are written in the market's.
public struct ReadyLinesWorkflow: ReadyLinesOffering {
    private let bank: any PhraseBankReading
    private let records: any CoachRecordStore
    private let kinds: TokenKinds

    /// - Parameters:
    ///   - records: What each CV made with the coach keeps beside it.
    public init(bank: any PhraseBankReading, records: any CoachRecordStore, kinds: TokenKinds) {
        self.bank = bank
        self.records = records
        self.kinds = kinds
    }

    @concurrent public func offer(
        for cv: CVID, in language: DocumentLanguage?, qualifications: [String: Bool?]
    ) async -> ReadyLinesOffer {
        guard let record = await records.record(of: cv), let market = record.market,
              let trade = record.trade else { return .none }
        let named = await bank.namedFiles(of: market)
        let files = named.map(\.file)
        let told = record.answering(qualifications).qualifications
        let answers = TradeAnswers(record, trade: trade), held = Set(told.filter(\.value).keys)
        let gaps = Set(GenericSlot.allCases.map(\.rawValue)).union(kinds.slots.keys)
        guard let offer = files.offer(to: answers.holding(held), seed: cv.raw.uuidString, knowing: gaps),
              let picked = files.flatMap(\.trades).first(where: { $0.id == answers.trade }) else { return .none }
        func isToAsk(_ qualification: String) -> Bool {
            told[qualification] == nil && kinds.flags[qualification] == .legalQualification
        }
        let isInAnotherLanguage = language.map { $0.primary != market.languageTag } ?? false
        if !isInAnotherLanguage, let missing = offer.missing, isToAsk(missing) {
            return .asks(qualification: missing, trade: picked.names.title(for: answers.gender))
        }
        // Nobody said that they lack a qualification the app has no question for, so no close trade takes its place
        let offersNone = isInAnotherLanguage || offer.missing.map { told[$0] == nil } ?? false
        let hashes = Dictionary(named.map { ($0.file.part, $0.hash) }, uniquingKeysWith: { first, _ in first })
        var skills: [LineProposal] = [], sources: [LineID: ReadyLineSource] = [:]
        for line in offer.lines where line.line.section == .skill {
            guard let file = hashes[line.part], let skill = Self.skill(line, from: file) else { continue }
            skills.append(skill)
            sources[skill.line.id] = ReadyLineSource(line)
        }
        let names = files.qualificationNames
        var asked: [String] = []
        for qualification in [picked.needs, offer.missing].compactMap(\.self) + picked.qualifications
        where !asked.contains(qualification) { asked.append(qualification) }
        // What the person would be offered with the qualifications they lack; every one of a trade they may not do
        let lacking = Set(asked.filter { !held.contains($0) && (offer.missing != nil || !isToAsk($0)) })
        func offeredIDs(lacking qualifications: Set<String>) -> Set<String> {
            let holding = answers.holding(held.union(lacking).subtracting(qualifications))
            return Set((files.offer(to: holding, seed: cv.raw.uuidString, knowing: gaps)?.lines ?? []).map(\.line.id))
        }
        let withAll = offeredIDs(lacking: []).subtracting(offer.lines.map(\.line.id))
        var reserved: [String: Set<LineID>] = [:]
        for qualification in lacking {
            reserved[qualification] = Set(
                withAll.subtracting(offeredIDs(lacking: [qualification])).compactMap(LineID.init))
        }
        return .lines(OfferedLines(
            trade: (offersNone ? picked : offer.trade).names.title(for: answers.gender),
            isCloseTrade: !offersNone && Set(offer.trade.identities).isDisjoint(with: picked.identities),
            isInAnotherLanguage: isInAnotherLanguage,
            answered: asked.compactMap { qualification in
                guard kinds.flags[qualification] == .legalQualification else { return nil }
                return told[qualification].map {
                    QualificationAnswer(
                        qualification: qualification, holds: $0, isRequired: qualification == picked.needs,
                        name: names[qualification])
                }
            },
            unanswered: offersNone ? [] : offer.trade.qualifications.filter(isToAsk),
            skills: offersNone ? [] : skills, sources: sources,
            examples: offersNone ? [] : offer.lines.compactMap(Self.example), reserved: reserved))
    }

    @concurrent public func keep(_ answer: ChangedAnswer, for cv: CVID) async throws(CoachRecordFailure) {
        try await records.change(recordOf: cv) { record in
            guard answer.holds == false || record.qualifications[answer.qualification] == answer.before else { return }
            record.qualifications[answer.qualification] = answer.holds
        }
    }

    /// The phrase as an example; nil for a skill, a phrase of the public databases, or one that waits for a value of
    /// the person's.
    private static func example(_ offered: OfferedLine) -> PhraseExample? {
        let place: PhraseExample.Place
        switch offered.line.section {
        case .profile: place = .profile
        case .duty: place = .duties
        case .skill: return nil
        }
        let hasGap = offered.filled.pieces.contains { if case .gap = $0 { true } else { false } }
        guard offered.part == .curated, !hasGap, let id = LineID(offered.line.id) else { return nil }
        return PhraseExample(id: id, text: offered.filled.text, place: place)
    }

    /// The skill as a proposal; the bank's reader refuses every line that would give none.
    private static func skill(_ offered: OfferedLine, from file: FormHash) -> LineProposal? {
        guard let id = LineID(offered.line.id), let line = TradeLine(id: id, source: offered.line.source)
        else { return nil }
        let pieces = offered.filled.pieces.compactMap(piece)
        let holdsAnswer = pieces.contains { if case .answer = $0 { true } else { false } }
        return LineProposal(line: line, form: file, place: .skills, pieces: pieces,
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

private extension CoachRecord {
    /// The record with these answers over its own; nil takes one back.
    func answering(_ given: [String: Bool?]) -> CoachRecord {
        var record = self
        for (qualification, holds) in given { record.qualifications[qualification] = holds }
        return record
    }
}

private extension TradeAnswers {
    /// What the coach kept, with no qualification held yet.
    init(_ record: CoachRecord, trade: String) {
        self.init(
            trade: trade, gender: record.gender, band: nil,
            slots: record.years.map { [GenericSlot.years.rawValue: String($0)] } ?? [:], flags: [], roles: [],
            employerTypes: [], goals: [], qualities: [])
    }

    func holding(_ flags: Set<String>) -> TradeAnswers {
        TradeAnswers(trade: trade, gender: gender, band: band, slots: slots, flags: flags, roles: roles,
                     employerTypes: employerTypes, goals: goals, qualities: qualities)
    }
}
