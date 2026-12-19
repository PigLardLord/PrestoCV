// MARK: - The filled CV

/// The CV of one person: the lines of the trade's CV their answers support, in one wording each.
public struct FilledCV: Sendable, Equatable, Encodable {
    public let trade: String
    public let market: Market
    /// The professional title the CV is headed by: the trade's name in the person's gender, or its shown name (#507);
    /// nil for a person of another trade.
    public let title: String?
    /// The person's role in the job whose duties `roles` lists: the trade's name, as the title, until the person names
    /// their own role in each job; nil for a person of another trade.
    public let role: String?
    public let summary: [FilledLine]
    public let roles: [FilledLine]
    public let skills: [FilledLine]
    public let norms: [NormRef]
    public let goals: [String]
    public let qualities: [String]
    /// Why the CV has no line: the trade the person picked when it is not this CV's trade, else nil.
    public let anotherTrade: String?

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

/// A printed line: the id of the line in the trade's CV, the place of the wording picked for the person among the
/// line's wordings, and the text of that wording filled with their answers. The place is not part of the JSON the
/// `fill` command prints; the page that shows the CVs to the owner reads it.
public struct FilledLine: Sendable, Equatable, Encodable {
    public let id: String
    /// The index of the picked wording in the `forms` of the line.
    public let wording: Int
    public let text: String

    public init(id: String, wording: Int, text: String) {
        self.id = id
        self.wording = wording
        self.text = text
    }

    private enum CodingKeys: String, CodingKey {
        case id, text
    }
}

// MARK: - Filling

/// Fills the trade's CV for one person. Pure: the same CV, answers and seed always give the same CV.
///
/// A line is printed only when the answers meet every condition it requires and answer every slot of the wording
/// picked, and a blank answer (empty, or only spaces and line breaks) answers nothing; goals and qualities are only the
/// person's own. A number slot, `{anni|anno|anni}`, prints the answer and the noun after it, in the singular after one.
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
/// or by its shown name when they gave none (`TradeNames.title(for:)`), and the job names the same as its role.
///
/// A person who picked another trade than the CV's (`answers.trade != cv.trade`) is never given a CV of the wrong
/// trade: they get no title, role or line of this CV, no summary and none of its norms, only their own goals and
/// qualities, and the result names the trade they picked (`anotherTrade`). The CV has no wording that is the trade's
/// own and still true of someone else, so the plain summary is none rather than words the person did not say. A person
/// of the CV's trade is filled whatever they answered: an answer outside the form (`TradeAnswers.outside`) only goes
/// unused.
public func fill(_ cv: TradeCV, answers: TradeAnswers, seed: String) -> FilledCV {
    guard answers.trade == cv.trade else {
        return FilledCV(
            trade: cv.trade, market: cv.market, title: nil, role: nil, summary: [], roles: [], skills: [], norms: [],
            goals: answers.goals, qualities: answers.qualities, anotherTrade: answers.trade)
    }
    let filler = Filler(answers: answers, seed: seed)
    let sentences = SummaryBands.sentences(of: answers.band, in: cv.summary)
    let title = cv.names.title(for: answers.gender)
    return FilledCV(
        trade: cv.trade, market: cv.market, title: title, role: title,
        summary: filler.lines(sentences, atMost: PrintLimits.summary),
        roles: filler.lines(cv.roles, atMost: PrintLimits.roles), skills: filler.lines(cv.skills, atMost: PrintLimits.skills),
        norms: cv.norms.filter { $0.requires.allSatisfy(filler.isMet) }, goals: answers.goals, qualities: answers.qualities,
        anotherTrade: nil)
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

    /// The lines the person can print, at most `limit` of them: first the core, then one duty of their band, then those
    /// that need an answer they gave, then the others of their band, then the other lines in the order of `KeepPick`; the kept lines stay in the
    /// order of the form.
    func lines(_ lines: [Line], atMost limit: Int) -> [FilledLine] {
        let printable = lines.compactMap(printed)
        guard printable.count > limit else { return printable.map(\.filled) }
        let core = printable.indices.filter { printable[$0].keep == .core }
        let ofTheBand = printable.indices.filter { printable[$0].ofTheBand }
        // One place is kept for a duty of the person's level, so that answers never push out all of them (#507); a
        // core line of the level already is one.
        let reserved = core.contains(where: ofTheBand.contains) ? [] : ofTheBand.filter { !core.contains($0) }.prefix(1)
        let answered = printable.indices.filter { printable[$0].keep == .answered }
        let level = printable.indices.filter { printable[$0].keep == .level }
        let rank = { (index: Int) in (KeepPick.rank(seed: seed, line: printable[index].filled.id), index) }
        let others = printable.indices.filter { printable[$0].keep == .picked }.sorted { rank($0) < rank($1) }
        var seen = Set<Int>()
        let ordered = (core + reserved + answered + level + others).filter { seen.insert($0).inserted }
        let kept = Set(ordered.prefix(limit))
        return printable.indices.filter(kept.contains).map { printable[$0].filled }
    }

    /// Why a printable line is kept when a section has more than it prints, first to last.
    private enum Keep {
        /// The core of the trade.
        case core
        /// A line that needs an answer the person gave: a flag, role or employer type they stated, or a slot they
        /// filled.
        case answered
        /// A line that needs the person's own band: a duty of their level.
        case level
        /// Any other line, kept in the order the seed picks.
        case picked
    }

    /// A line as printed for the person and why it is kept; nil when they cannot print it.
    private func printed(_ line: Line) -> (filled: FilledLine, keep: Keep, ofTheBand: Bool)? {
        guard line.requires.allSatisfy(isMet) else { return nil }
        let usable = line.forms.enumerated().compactMap { place, forms in
            wording(forms).flatMap { wording in
                filled(wording).map {
                    (place: place, text: $0, gendered: forms.isGendered, slotted: !SlotText.slots(of: wording).isEmpty)
                }
            }
        }
        let inTheirGender = usable.filter(\.gendered)
        let readable = inTheirGender.isEmpty ? usable : inTheirGender
        guard !readable.isEmpty else { return nil }
        let picked = readable[WordingPick.index(seed: seed, line: line.id, among: readable.count)]
        let filled = FilledLine(id: line.id, wording: picked.place, text: picked.text)
        let stated = line.requires.contains { !$0.negated && $0.kind != .band }
        let ofTheBand = line.requires.contains { !$0.negated && $0.kind == .band }
        let keep: Keep = line.core ? .core : stated || picked.slotted ? .answered : ofTheBand ? .level : .picked
        return (filled, keep, ofTheBand)
    }

    func isMet(_ requirement: Requirement) -> Bool {
        if requirement.kind == .band, answers.band == nil { return false }
        let stated: Set<String> = switch requirement.kind {
        case .flag: answers.flags
        case .role: answers.roles
        case .had: answers.employerTypes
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

    /// The wording with each slot replaced by the person's answer, a number slot followed by its noun, or nil when a
    /// slot has no answer or a blank one.
    private func filled(_ wording: String) -> String? {
        guard let pieces = SlotText.pieces(of: wording) else { return nil }
        var text = ""
        for piece in pieces {
            switch piece {
            case .text(let words): text += words
            case .slot(let name):
                guard let value = answer(name) else { return nil }
                text += value
            case .counted(let name, let one, let other):
                guard let value = answer(name) else { return nil }
                text += value + " " + SlotText.noun(after: value, one: one, other: other)
            }
        }
        return text
    }

    /// The person's answer to a slot, or nil when they gave none or a blank one.
    private func answer(_ slot: String) -> String? {
        guard let value = answers.slots[slot], !value.allSatisfy(\.isWhitespace) else { return nil }
        return value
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
