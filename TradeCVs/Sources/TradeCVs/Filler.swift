// MARK: - The filled CV

/// The CV of one person: the lines of the trade's CV their answers support, in one wording each.
public struct FilledCV: Sendable, Equatable, Encodable {
    public let trade: String
    public let market: Market
    /// The professional title the CV is headed by: the trade's name in the person's gender, or its shown name (#507);
    /// nil for a person of another trade.
    public let title: String?
    /// The name of the person's job, whose duties `roles` lists: the name the trade gives the one workplace the person
    /// gave, in their gender, where the market names the job there otherwise (`TradeCV.roleNames`, #858); else the
    /// trade's name, as the title. Nil for a person of another trade.
    public let role: String?
    public let summary: [FilledLine]
    public let roles: [FilledLine]
    public let skills: [FilledLine]
    public let norms: [NormRef]
    public let goals: [String]
    public let qualities: [String]
    /// Why the CV has no line: the trade the person picked when it is not this CV's trade, else nil.
    public let anotherTrade: String?

    /// What the filler does with a line that lacks only an answer: one of its slots has none, or a blank one.
    public enum Gaps: Sendable {
        /// The line is kept with a gap where each missing answer goes (#850), for the person to fill in.
        case kept
        /// The line is left out, as a CV that is only printed needs, such as the pilot's renders.
        case dropped
    }

    public init(
        trade: String, market: Market, title: String?, role: String?, summary: [FilledLine], roles: [FilledLine],
        skills: [FilledLine], norms: [NormRef], goals: [String], qualities: [String], anotherTrade: String?
    ) {
        self.anotherTrade = anotherTrade
        self.trade = trade
        self.market = market
        self.title = title
        self.role = role
        self.summary = summary
        self.roles = roles
        self.skills = skills
        self.norms = norms
        self.goals = goals
        self.qualities = qualities
    }
}

/// A line of the person's CV: the id of the line in the trade's CV, the place of the wording picked for the person
/// among the line's wordings, and that wording in pieces: its words, the person's answer in each slot they answered,
/// and a gap in each slot they did not (#850). Its JSON holds the id and the text, and a line with a gap has none:
/// writing one throws. The page that shows the CVs to the owner reads the place.
public struct FilledLine: Sendable, Equatable, Encodable {
    public let id: String
    /// The index of the picked wording in the `forms` of the line.
    public let wording: Int
    public let pieces: [Piece]

    public init(id: String, wording: Int, pieces: [Piece]) {
        self.id = id
        self.wording = wording
        self.pieces = pieces
    }

    /// The pieces joined, for a caller that only prints: the words and the answers as printed, nothing for a gap. A
    /// line with a gap reads incomplete; a caller that prints fills with `gaps: .dropped` and never gets one.
    public var text: String { pieces.map(\.text).joined() }

    /// A piece of a filled wording.
    public enum Piece: Sendable, Equatable {
        /// Words of the wording, printed as written.
        case text(String)
        /// A slot the person answered, and their answer.
        case answer(Slot, value: String)
        /// A slot the person did not answer, or answered with a blank: the line waits for that answer.
        case gap(Slot)

        /// What the piece prints: its words, the answer as its slot prints it, or nothing for a gap.
        public var text: String {
            switch self {
            case .text(let words): words
            case .answer(let slot, let value): slot.printed(value)
            case .gap: ""
            }
        }
    }

    /// A slot of a wording, by its token, which the vocabulary declares.
    public enum Slot: Sendable, Equatable {
        /// `{employer}`: the answer is printed as given.
        case plain(String)
        /// `{years|anno|anni}`: the answer is a number, printed with `one` after the number one and `other` after any
        /// other, so a gap keeps both until the answer comes.
        case counted(String, one: String, other: String)

        public var token: String {
            switch self {
            case .plain(let token), .counted(let token, _, _): token
            }
        }

        /// An answer as the slot prints it: as given, or a number followed by its noun.
        public func printed(_ answer: String) -> String {
            switch self {
            case .plain: answer
            case .counted(_, let one, let other): answer + " " + SlotText.noun(after: answer, one: one, other: other)
            }
        }
    }

    private enum CodingKeys: String, CodingKey {
        case id, text
    }

    /// Writes the id and the text. A line with a gap has no text to write, only part of one, so writing it throws
    /// rather than print a sentence that stops where the answer goes; a caller that writes a CV fills it with
    /// `gaps: .dropped`.
    public func encode(to encoder: any Encoder) throws {
        guard !hasGap else {
            let context = EncodingError.Context(
                codingPath: encoder.codingPath, debugDescription: "line \(id) has a gap: fill with gaps dropped")
            throw EncodingError.invalidValue(self, context)
        }
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(text, forKey: .text)
    }
}

// MARK: - Filling

/// Fills the trade's CV for one person. Pure: the same CV, answers, seed and `gaps` always give the same CV.
///
/// A line is filled only when the answers meet every condition it requires; goals and qualities are only the person's
/// own. A slot takes the person's answer, and a blank answer (empty, or only spaces and line breaks) answers nothing. A
/// number slot, `{anni|anno|anni}`, prints the answer and the noun after it, in the singular after one. A wording whose
/// every slot is answered is read before one with a gap; a line none of whose wordings can be filled whole is kept
/// with a gap in each slot left without an answer (#850), or left out with `gaps: .dropped`, which a caller that prints
/// passes; `gaps` has no default, so that each caller says which it needs. A gap is no answer the person gave.
///
/// The seed (one per person) picks among a line's wordings, so two people with the same answers read different CVs. A
/// person who gave a gender reads the gendered wordings of a line that has some they can fill, so that the trade is
/// named in their gender; a person who gave none, or whose gendered wordings cannot be filled, reads the neutral
/// ones. A section prints at most `PrintLimits` lines: the core of the trade first, which the check keeps within the
/// limit, so that no core line is ever left out (#507: a person with many answers lost lockout and preventive
/// maintenance); then one line that needs the person's own band, a duty of their level, which the check keeps a place
/// for (#507: experienced and senior people lost theirs to answers and to lines anyone does); then those that need an
/// answer the person gave, in the form's order; then the other duties of their level, in the form's order; then other
/// lines in an order the seed picks. The kept lines print in the form's order. A
/// norm is printed when the answers meet its requirements. The CV is headed by the trade's name in the person's gender,
/// or by its shown name when they gave none (`TradeNames.title(for:)`), whatever the workplace: the title is the trade
/// and its qualification. The job is named the same, unless the person gave exactly one employer type and the trade
/// names the job there otherwise (`TradeCV.roleNames`): then the job takes that name, in the person's gender (#858).
/// With several employer types, even one outside the form, the job keeps the trade's name: it lists the duties of
/// every workplace.
///
/// A person who picked another trade than the CV's (`answers.trade != cv.trade`) is never given a CV of the wrong
/// trade: they get no title, role or line of this CV, no summary and none of its norms, only their own goals and
/// qualities, and the result names the trade they picked (`anotherTrade`). The CV has no wording that is the trade's
/// own and still true of someone else, so the plain summary is none rather than words the person did not say. A person
/// of the CV's trade is filled whatever they answered: an answer outside the form (`TradeAnswers.outside`) only goes
/// unused by the lines, and an employer type outside it still counts as a workplace, so the job keeps the trade's name.
public func fill(_ cv: TradeCV, answers: TradeAnswers, seed: String, gaps: FilledCV.Gaps) -> FilledCV {
    guard answers.trade == cv.trade else {
        return FilledCV(
            trade: cv.trade, market: cv.market, title: nil, role: nil, summary: [], roles: [], skills: [], norms: [],
            goals: answers.goals, qualities: answers.qualities, anotherTrade: answers.trade)
    }
    let filler = Filler(answers: answers, seed: seed, gaps: gaps)
    let sentences = SummaryBands.sentences(of: answers.band, in: cv.summary)
    let title = cv.names.title(for: answers.gender)
    return FilledCV(
        trade: cv.trade, market: cv.market, title: title, role: cv.roleName(for: answers) ?? title,
        summary: filler.lines(sentences, atMost: PrintLimits.summary),
        roles: filler.lines(cv.roles, atMost: PrintLimits.roles), skills: filler.lines(cv.skills, atMost: PrintLimits.skills),
        norms: cv.norms.filter { $0.requires.allSatisfy(filler.isMet) }, goals: answers.goals, qualities: answers.qualities,
        anotherTrade: nil)
}

extension TradeCV {
    /// The name the trade gives the job at the one workplace the person gave, in their gender; nil when they gave
    /// none, several (one job lists the duties of all of them), one the trade names nothing at, or one the vocabulary
    /// does not declare (a CV built or read without its check may name one).
    func roleName(for answers: TradeAnswers) -> String? {
        guard answers.employerTypes.count == 1, let type = answers.employerTypes.first,
              vocabulary.employerTypes.contains(type), let name = roleNames[type]
        else { return nil }
        return name.name(for: answers.gender)
    }
}

/// The most lines a filled CV prints in each section, from the recruiter's reading of the pilot (#813): a reader takes
/// in two or three summary sentences, six to eight duties of a job and about eight skills, and skips the rest.
enum PrintLimits {
    static let summary = 3
    static let roles = 8
    static let skills = 8
}

/// The summary of a person's band. A CV read from a form has exactly one entry for each band; one built in memory may
/// not, and then no entry is the person's: the summary stays empty rather than take the first of two.
enum SummaryBands {
    static func sentences(of band: Band?, in summary: [SummaryBand]) -> [Line] {
        let entries = summary.filter { $0.band == band }
        guard entries.count == 1 else { return [] }
        return entries[0].sentences
    }
}

/// The answers and the seed of one person, applied line by line.
struct Filler {
    let answers: TradeAnswers
    let seed: String
    let gaps: FilledCV.Gaps

    /// The lines the person can print, at most `limit` of them: first the core, then the lines they can print whole,
    /// then those with a gap (#850). The last two groups are each kept in the same order: one duty of their band,
    /// then the lines that need an answer they gave, then the others of their band, then the other lines in the order
    /// of `KeepPick`. The kept lines stay in the order of the form.
    func lines(_ lines: [Line], atMost limit: Int) -> [FilledLine] {
        let printable = lines.compactMap(printed)
        guard printable.count > limit else { return printable.map(\.filled) }
        let core = printable.indices.filter { printable[$0].keep == .core }
        let others = printable.indices.filter { printable[$0].keep != .core }
        // A line with a gap waits for an answer: it never takes the place of a line the person can print whole.
        let whole = others.filter { !printable[$0].filled.hasGap }
        let gapped = others.filter { printable[$0].filled.hasGap }
        // One place is kept for a duty of the person's level, so that answers never push out all of them (#507); a
        // core line of the level already is one.
        let reserving = !core.contains { printable[$0].ofTheBand }
        let ordered = core + [whole, gapped].flatMap { order($0, of: printable, reserving: reserving) }
        let kept = Set(ordered.prefix(limit))
        return printable.indices.filter(kept.contains).map { printable[$0].filled }
    }

    /// The lines at `indices` in the order they are kept: one duty of the person's band when `reserving`, then those
    /// that need an answer they gave, then the others of their band, then the rest in the order of `KeepPick`.
    private func order(_ indices: [Int], of printable: [Printable], reserving: Bool) -> [Int] {
        let reserved = reserving ? Array(indices.filter { printable[$0].ofTheBand }.prefix(1)) : []
        let answered = indices.filter { printable[$0].keep == .answered }
        let level = indices.filter { printable[$0].keep == .level }
        let rank = { (index: Int) in (KeepPick.rank(seed: seed, line: printable[index].filled.id), index) }
        let picked = indices.filter { printable[$0].keep == .picked }.sorted { rank($0) < rank($1) }
        var seen = Set<Int>()
        return (reserved + answered + level + picked).filter { seen.insert($0).inserted }
    }

    /// Why a printable line is kept when a section has more than it prints, first to last.
    private enum Keep {
        /// The core of the trade.
        case core
        /// A line that needs an answer the person gave: a flag, role or employer type they stated, or a slot they
        /// filled. A gap is no answer.
        case answered
        /// A line that needs the person's own band: a duty of their level.
        case level
        /// Any other line, kept in the order the seed picks.
        case picked
    }

    /// A line as filled for the person, why it is kept, and whether it needs their band.
    private typealias Printable = (filled: FilledLine, keep: Keep, ofTheBand: Bool)

    /// A line as filled for the person and why it is kept; nil when they cannot have it.
    private func printed(_ line: Line) -> Printable? {
        guard line.requires.allSatisfy(isMet), let filled = filled(id: line.id, forms: line.forms) else { return nil }
        let stated = line.requires.contains { !$0.negated && $0.kind != .band }
        let ofTheBand = line.requires.contains { !$0.negated && $0.kind == .band }
        let answered = filled.pieces.contains(where: \.isAnswer)
        let keep: Keep = line.core ? .core : stated || answered ? .answered : ofTheBand ? .level : .picked
        return (filled, keep, ofTheBand)
    }

    /// The wording picked for the person among `forms`, the wordings of the line `id`: whole before one with a gap,
    /// then in their gender before a neutral one, then by the seed. Nil when they can have none.
    func filled(id: String, forms: [Forms]) -> FilledLine? {
        let wordings = forms.enumerated().compactMap { place, forms in
            wording(forms).flatMap(pieces).map { (place: place, pieces: $0, gendered: forms.isGendered) }
        }
        // A gap only keeps a line that no wording can be filled whole for.
        let whole = wordings.filter { !$0.pieces.contains(where: \.isGap) }
        let usable = whole.isEmpty && gaps == .kept ? wordings : whole
        let inTheirGender = usable.filter(\.gendered)
        let readable = inTheirGender.isEmpty ? usable : inTheirGender
        guard !readable.isEmpty else { return nil }
        let picked = readable[WordingPick.index(seed: seed, line: id, among: readable.count)]
        return FilledLine(id: id, wording: picked.place, pieces: picked.pieces)
    }

    func isMet(_ requirement: Requirement) -> Bool {
        if requirement.kind == .band, answers.band == nil { return false }
        let stated: Set<String> = switch requirement.kind {
        case .flag: answers.flags
        case .role: answers.roles
        case .had: answers.employerTypes
        // The person's one workplace: an employer type outside the form counts as a second one, as for the job's name.
        case .only: answers.employerTypes.count == 1 ? answers.employerTypes : []
        case .band: Set(answers.band.map { [$0.rawValue] } ?? [])
        }
        return stated.contains(requirement.token) != requirement.negated
    }

    /// The wording for the person: a neutral one always, a gendered one only in the gender they chose.
    private func wording(_ forms: Forms) -> String? {
        switch (forms, answers.gender) {
        case (.neutral(let text), _): text
        case (.gendered(let masculine, _), .masculine): masculine
        case (.gendered(_, let feminine), .feminine): feminine
        case (.gendered, nil): nil
        }
    }

    /// The wording in pieces: its words, the person's answer in each slot they answered and a gap in each other; nil
    /// when the wording cannot be read.
    private func pieces(_ wording: String) -> [FilledLine.Piece]? {
        SlotText.pieces(of: wording)?.map { piece in
            switch piece {
            case .text(let words): .text(words)
            case .slot(let name): filled(.plain(name))
            case .counted(let name, let one, let other): filled(.counted(name, one: one, other: other))
            }
        }
    }

    /// The slot with the person's answer, or a gap when they gave none or a blank one.
    private func filled(_ slot: FilledLine.Slot) -> FilledLine.Piece {
        answer(slot.token).map { .answer(slot, value: $0) } ?? .gap(slot)
    }

    /// The person's answer to a slot, or nil when they gave none or a blank one.
    private func answer(_ slot: String) -> String? {
        guard let value = answers.slots[slot], !value.allSatisfy(\.isWhitespace) else { return nil }
        return value
    }
}

extension FilledLine {
    /// Whether a slot of the line waits for an answer.
    var hasGap: Bool { pieces.contains(where: \.isGap) }
}

extension FilledLine.Piece {
    var isGap: Bool {
        if case .gap = self { true } else { false }
    }

    var isAnswer: Bool {
        if case .answer = self { true } else { false }
    }
}

/// The order in which a person's lines that are neither answered nor core are kept: by the same hash as `WordingPick`,
/// over the seed, a 0xFE byte (never in UTF-8, and not the 0xFF of a wording's pick) and the line id, so that two people
/// keep different lines and one person keeps the same ones on every run.
enum KeepPick {
    static func rank(seed: String, line: String) -> UInt64 {
        WordingPick.mixed(WordingPick.fnv1a(Array(seed.utf8) + [separator] + Array(line.utf8)))
    }

    static let separator: UInt8 = 0xFE
}

/// Picks one wording of a line for a person by a hash that is the same in every process and on every platform:
/// FNV-1a over the bytes of the seed, a 0xFF byte (never in UTF-8, so no seed and line id read as another pair) and the
/// bytes of the line id, then a 64-bit finaliser so that every bit of the input reaches the low bits a
/// small count keeps. Never `Hasher`, which changes from one process to the next.
enum WordingPick {
    static func index(seed: String, line: String, among count: Int) -> Int {
        Int(mixed(fnv1a(Array(seed.utf8) + [separator] + Array(line.utf8))) % UInt64(count))
    }

    /// Between the seed and the line id: a byte that no UTF-8 text holds.
    static let separator: UInt8 = 0xFF

    static func fnv1a(_ bytes: [UInt8]) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in bytes {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01b3
        }
        return hash
    }

    /// The finaliser of MurmurHash3 (fmix64): FNV-1a alone leaves its low bits to the low bits of each byte, so two
    /// seeds that differ in a higher bit of one character would pick the same wordings out of two or four.
    static func mixed(_ hash: UInt64) -> UInt64 {
        var mixed = hash
        mixed ^= mixed >> 33
        mixed &*= 0xff51_afd7_ed55_8ccd
        mixed ^= mixed >> 33
        mixed &*= 0xc4ce_b9fe_1a85_ec53
        mixed ^= mixed >> 33
        return mixed
    }
}
