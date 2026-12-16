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
    /// Why the CV has no line: the trade the person picked when it is not this CV's trade, else nil.
    public let anotherTrade: String?

    public init(
        trade: String, market: Market, summary: [FilledLine], roles: [FilledLine], skills: [FilledLine],
        norms: [NormRef], goals: [String], qualities: [String], anotherTrade: String?
    ) {
        self.anotherTrade = anotherTrade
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
/// picked, and a blank answer (empty, or only spaces and line breaks) answers nothing; goals and qualities are only the person's own. The seed (one per person) picks among a line's wordings, so
/// two people with the same answers read different CVs.
///
/// A person who picked another trade than the CV's (`answers.trade != cv.trade`) is never given a CV of the wrong
/// trade: they get no line of this CV, no summary and none of its norms, only their own goals and qualities, and the
/// result names the trade they picked (`anotherTrade`). The CV has no wording that is the trade's own and still true
/// of someone else, so the plain summary is none rather than words the person did not say. A person of the CV's trade
/// is filled whatever they answered: an answer outside the form (`TradeAnswers.outside`) only goes unused.
public func fill(_ cv: TradeCV, answers: TradeAnswers, seed: String) -> FilledCV {
    guard answers.trade == cv.trade else {
        return FilledCV(
            trade: cv.trade, market: cv.market, summary: [], roles: [], skills: [], norms: [], goals: answers.goals,
            qualities: answers.qualities, anotherTrade: answers.trade)
    }
    let filler = Filler(answers: answers, seed: seed)
    let sentences = SummaryBands.sentences(of: answers.band, in: cv.summary)
    return FilledCV(
        trade: cv.trade, market: cv.market, summary: filler.lines(sentences), roles: filler.lines(cv.roles),
        skills: filler.lines(cv.skills), norms: cv.norms, goals: answers.goals, qualities: answers.qualities, anotherTrade: nil)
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

    func lines(_ lines: [Line]) -> [FilledLine] {
        lines.compactMap { line in
            guard line.requires.allSatisfy(isMet) else { return nil }
            let usable = line.forms.enumerated().compactMap { place, forms in
                wording(forms).flatMap(filled).map { (place: place, text: $0) }
            }
            guard !usable.isEmpty else { return nil }
            let picked = usable[WordingPick.index(seed: seed, line: line.id, among: usable.count)]
            return FilledLine(id: line.id, wording: picked.place, text: picked.text)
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

    /// The wording with each slot replaced by the person's answer, or nil when a slot has no answer or a blank one.
    private func filled(_ wording: String) -> String? {
        guard let pieces = SlotText.pieces(of: wording) else { return nil }
        var text = ""
        for piece in pieces {
            switch piece {
            case .text(let words): text += words
            case .slot(let name):
                guard let value = answers.slots[name], !value.allSatisfy(\.isWhitespace) else { return nil }
                text += value
            }
        }
        return text
    }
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
