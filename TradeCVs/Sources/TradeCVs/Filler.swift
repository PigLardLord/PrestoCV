// MARK: - The filled CV

/// The CV of one person: the lines of the trade's CV their answers support, in one wording each.
public struct FilledCV: Sendable, Equatable, Encodable {
    public let trade: String
    public let market: Market
    public let summary: [FilledLine]
    public let roles: [FilledLine]
    public let skills: [FilledLine]
    public let norms: [NormRef]
    public let goals: [String]
    public let qualities: [String]

    public init(
        trade: String, market: Market, summary: [FilledLine], roles: [FilledLine], skills: [FilledLine],
        norms: [NormRef], goals: [String], qualities: [String]
    ) {
        self.trade = trade
        self.market = market
        self.summary = summary
        self.roles = roles
        self.skills = skills
        self.norms = norms
        self.goals = goals
        self.qualities = qualities
    }
}

/// A printed line: the id of the line in the trade's CV and the wording picked for the person.
public struct FilledLine: Sendable, Equatable, Encodable {
    public let id: String
    public let text: String

    public init(id: String, text: String) {
        self.id = id
        self.text = text
    }
}

// MARK: - Filling

/// Fills the trade's CV for one person. Pure: the same CV, answers and seed always give the same CV.
///
/// A line is printed only when the answers meet every condition it requires and answer every slot of the wording
/// picked; goals and qualities are only the person's own. The seed (one per person) picks among a line's wordings, so
/// two people with the same answers read different CVs.
public func fill(_ cv: TradeCV, answers: TradeAnswers, seed: String) -> FilledCV {
    let filler = Filler(answers: answers, seed: seed)
    let sentences = cv.summary.first { $0.band == answers.band }?.sentences ?? []
    return FilledCV(
        trade: cv.trade, market: cv.market, summary: filler.lines(sentences), roles: filler.lines(cv.roles),
        skills: filler.lines(cv.skills), norms: cv.norms, goals: answers.goals, qualities: answers.qualities)
}

/// The answers and the seed of one person, applied line by line.
struct Filler {
    let answers: TradeAnswers
    let seed: String

    func lines(_ lines: [Line]) -> [FilledLine] {
        lines.compactMap { line in
            guard line.requires.allSatisfy(isMet) else { return nil }
            let usable = line.forms.compactMap(wording).compactMap(filled)
            guard !usable.isEmpty else { return nil }
            return FilledLine(id: line.id, text: usable[WordingPick.index(seed: seed, line: line.id, among: usable.count)])
        }
    }

    private func isMet(_ requirement: Requirement) -> Bool {
        let stated = switch requirement.kind {
        case .flag: answers.flags
        case .role: answers.roles
        case .had: answers.employerTypes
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

    /// The wording with each slot replaced by the person's answer, or nil when a slot has no answer.
    private func filled(_ wording: String) -> String? {
        guard let pieces = SlotText.pieces(of: wording) else { return nil }
        var text = ""
        for piece in pieces {
            switch piece {
            case .text(let words): text += words
            case .slot(let name):
                guard let value = answers.slots[name] else { return nil }
                text += value
            }
        }
        return text
    }
}

/// Picks one wording of a line for a person by a hash that is the same in every process and on every platform:
/// FNV-1a over the seed and the line id, then a 64-bit finaliser so that every bit of the input reaches the low bits a
/// small count keeps. Never `Hasher`, which changes from one process to the next.
enum WordingPick {
    static func index(seed: String, line: String, among count: Int) -> Int {
        Int(mixed(fnv1a(seed + "\u{1F}" + line)) % UInt64(count))
    }

    static func fnv1a(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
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
