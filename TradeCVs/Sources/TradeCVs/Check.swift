import Foundation

// MARK: - The norms of a market

/// The norms a market recognises, from an official list: a CV may name only norms that are on its market's list.
public struct NormList: Sendable, Equatable {
    public let market: Market
    public let list: String
    /// The day the list was read from its official source.
    public let date: String
    public let entries: [NormEntry]
    /// The address of the official list, for a reader to open it. Nothing checks it: the page that shows the CVs links it.
    public let url: String?

    public init(market: Market, list: String, date: String, entries: [NormEntry]) {
        self.init(market: market, list: list, date: date, entries: entries, url: nil)
    }

    public init(market: Market, list: String, date: String, entries: [NormEntry], url: String?) {
        self.market = market
        self.list = list
        self.date = date
        self.entries = entries
        self.url = url
    }

    /// Reads a list as JSON. An unknown key or a missing field fails, with the path of the field. So does a date that is not
    /// a real day written `yyyy-mm-dd`, an entry whose address is not `https` or whose title is empty, and an id that repeats.
    public static func decoded(from json: Data) throws(FormError) -> NormList {
        try strictlyDecoded(NormList.self, from: json)
    }
}

/// One norm of a list: its id, its official title and the official page that shows it.
public struct NormEntry: Sendable, Equatable {
    public let id: String
    public let title: String
    /// The official page of the norm, an `https` address.
    public let url: String

    public init(id: String, title: String, url: String) {
        self.id = id
        self.title = title
        self.url = url
    }
}

extension NormList: Decodable {
    enum Keys: String, CodingKey, CaseIterable {
        case market, list, date, entries, url
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: Keys.self)
        let date = try container.decode(String.self, forKey: .date)
        let entries = try container.decode([NormEntry].self, forKey: .entries)
        self.init(
            market: try container.decode(Market.self, forKey: .market),
            list: try container.decode(String.self, forKey: .list),
            date: date,
            entries: entries,
            url: try container.decodeIfPresent(String.self, forKey: .url))
        guard Self.isDay(date) else {
            throw DecodingError.dataCorruptedError(
                forKey: .date, in: container, debugDescription: "the date must be a day written yyyy-mm-dd")
        }
        var firstSeen: [String: Int] = [:]
        for (index, entry) in entries.enumerated() {
            if let first = firstSeen[entry.id] {
                throw DecodingError.dataCorrupted(DecodingError.Context(
                    codingPath: container.codingPath + [Keys.entries, IndexKey(index), NormEntry.Keys.id],
                    debugDescription: "the id repeats the id of entries[\(first)]"))
            }
            firstSeen[entry.id] = index
        }
    }

    /// Whether `written` is a real day of the calendar, written as four digits, two digits and two digits with hyphens.
    private static func isDay(_ written: String) -> Bool {
        let parts = written.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.map(\.count) == [4, 2, 2], parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
            let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]), (1...12).contains(month)
        else { return false }
        let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
        let lengths = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return (1...lengths[month - 1]).contains(day)
    }
}

/// An index of an array in a coding path.
private struct IndexKey: CodingKey {
    let intValue: Int?
    var stringValue: String { "\(intValue ?? 0)" }

    init(_ index: Int) { intValue = index }
    init?(intValue: Int) { self.intValue = intValue }
    init?(stringValue: String) { return nil }
}

extension NormEntry: Decodable {
    enum Keys: String, CodingKey, CaseIterable {
        case id, title, url
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: Keys.self)
        let title = try container.decode(String.self, forKey: .title)
        let url = try container.decode(String.self, forKey: .url)
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .title, in: container, debugDescription: "the title is empty")
        }
        guard url.hasPrefix("https://"), url.count > "https://".count else {
            throw DecodingError.dataCorruptedError(
                forKey: .url, in: container, debugDescription: "the address must start with https://")
        }
        self.init(id: try container.decode(String.self, forKey: .id), title: title, url: url)
    }
}

// MARK: - Faults

/// Something in a trade's CV that must not ship, or, for a warning, that a person should look at.
public struct Fault: Sendable, Equatable {
    public enum Kind: String, Sendable, Equatable, CaseIterable {
        /// A digit, or a capitalised word inside a sentence, outside a slot: a fact only the person can state.
        case statesAFact
        /// A line that repeats more than half the words of another line printed with it.
        case repeatsALine
        /// A norm that is not on its market's list, by id and title.
        case normNotOnList
        /// A line with gendered wordings only: a person who gives no gender never reads it (a warning).
        case onlyGendered
        /// A condition or a slot the vocabulary does not declare, or a brace left open.
        case undeclaredToken
        /// A summary sentence with fewer than two wordings.
        case tooFewWordings
    }

    public let kind: Kind
    /// Where the fault is: `roles.r2`, `summary.junior.s1`, `norms[0]`.
    public let place: String
    public let reason: String

    public init(kind: Kind, place: String, reason: String) {
        self.kind = kind
        self.place = place
        self.reason = reason
    }

    /// A warning is shown, and does not stop the CV.
    public var isWarning: Bool { kind == .onlyGendered }
}

// MARK: - Checking

/// The faults of a trade's CV against the norm lists of the markets. Pure.
///
/// Each line is checked for its tokens, its wordings and the facts it states; then every two lines printed together for
/// repeated words; then each norm against its market's list.
public func faults(of cv: TradeCV, norms: [NormList]) -> [Fault] {
    let check = LineCheck(cv: cv)
    let lines = PlacedLine.all(of: cv)
    let faultsOfEachLine = lines.flatMap(check.faults)
    let faultsOfRepeats = RepeatCheck.faults(among: lines)
    let faultsOfNorms = cv.norms.enumerated().compactMap { index, norm in
        NormCheck.fault(of: norm, at: index, market: cv.market, lists: norms)
    }
    return faultsOfEachLine + faultsOfRepeats + faultsOfNorms
}

/// A line with the place it has in the CV and, for a summary sentence, its band: lines of two bands are never printed
/// together.
struct PlacedLine {
    let place: String
    let line: Line
    let band: Band?

    static func all(of cv: TradeCV) -> [PlacedLine] {
        cv.summary.flatMap { band in
            band.sentences.map { PlacedLine(place: "summary.\(band.band.rawValue).\($0.id)", line: $0, band: band.band) }
        } + cv.roles.map { PlacedLine(place: "roles.\($0.id)", line: $0, band: nil) }
            + cv.skills.map { PlacedLine(place: "skills.\($0.id)", line: $0, band: nil) }
    }

    func isPrinted(with other: PlacedLine) -> Bool {
        guard let band, let otherBand = other.band else { return true }
        return band == otherBand
    }

    var texts: [String] { line.forms.flatMap(\.texts) }
}

/// The checks of one line on its own.
struct LineCheck {
    let cv: TradeCV

    func faults(of placed: PlacedLine) -> [Fault] {
        [tooFewWordings(placed), undeclaredToken(placed), onlyGendered(placed), statedFact(placed)].compactMap { $0 }
    }

    private func tooFewWordings(_ placed: PlacedLine) -> Fault? {
        let distinct = Set(placed.line.forms.map(\.texts)).count
        guard placed.band != nil, distinct < 2 else { return nil }
        return Fault(
            kind: .tooFewWordings, place: placed.place,
            reason: "a summary sentence needs at least two different wordings, it has \(distinct)")
    }

    private func undeclaredToken(_ placed: PlacedLine) -> Fault? {
        let vocabulary = cv.vocabulary
        var problems: [String] = []
        for requirement in placed.line.requires where !declared(requirement.kind).contains(requirement.token) {
            problems.append("the condition \(requirement.written) is not in the vocabulary")
        }
        for text in placed.texts {
            if SlotText.pieces(of: text) == nil {
                problems.append("a brace is left open in \"\(text)\"")
            }
            for slot in SlotText.slots(of: text) where !vocabulary.slots.contains(slot) {
                problems.append("the slot {\(slot)} is not in the vocabulary")
            }
        }
        guard !problems.isEmpty else { return nil }
        return Fault(kind: .undeclaredToken, place: placed.place, reason: problems.joined(separator: "; "))
    }

    private func declared(_ kind: Requirement.Kind) -> [String] {
        switch kind {
        case .flag: cv.vocabulary.flags
        case .role: cv.vocabulary.roles
        case .had: cv.vocabulary.employerTypes
        }
    }

    private func onlyGendered(_ placed: PlacedLine) -> Fault? {
        let gendered = placed.line.forms.allSatisfy { if case .gendered = $0 { true } else { false } }
        guard !placed.line.forms.isEmpty, gendered else { return nil }
        return Fault(
            kind: .onlyGendered, place: placed.place,
            reason: "every wording has a gender: a person who gives none never reads this line")
    }

    private func statedFact(_ placed: PlacedLine) -> Fault? {
        for text in placed.texts {
            if let fact = FactScan.firstFact(in: text, capitalsAreFacts: cv.market != .germany) {
                return Fault(
                    kind: .statesAFact, place: placed.place,
                    reason: "\"\(fact)\" in \"\(text)\" is a fact only the person can state: make it a slot")
            }
        }
        return nil
    }
}

/// Facts outside the slots of a wording: a digit, or a capitalised word that does not start a sentence.
enum FactScan {
    /// The first fact of a wording, or nil. A wording that cannot be read has none: its token check fails instead.
    static func firstFact(in wording: String, capitalsAreFacts: Bool) -> String? {
        guard let pieces = SlotText.pieces(of: wording) else { return nil }
        var startsASentence = true
        for piece in pieces {
            switch piece {
            case .slot:
                startsASentence = false
            case .text(let text):
                for token in SlotText.tokens(of: text) {
                    switch token {
                    case .number(let digit):
                        return String(digit)
                    case .word(let word):
                        if isFact(word, capitalsAreFacts: capitalsAreFacts, startsASentence: startsASentence) { return word }
                        startsASentence = false
                    case .sentenceEnd:
                        startsASentence = true
                    }
                }
            }
        }
        return nil
    }
}

extension FactScan {
    /// A word with a capital after its first letter (`iPhone`, `PLC`) is a name in every language. A word that starts
    /// with a capital is one outside the German market, unless it starts a sentence.
    fileprivate static func isFact(_ word: String, capitalsAreFacts: Bool, startsASentence: Bool) -> Bool {
        if word.dropFirst().contains(where: \.isUppercase) { return true }
        return capitalsAreFacts && !startsASentence && word.first?.isUppercase == true
    }
}

/// Lines printed together that say the same thing: more than half the words of one wording are in a wording of the
/// other.
enum RepeatCheck {
    static func faults(among lines: [PlacedLine]) -> [Fault] {
        var faults: [Fault] = []
        for later in lines.indices {
            for earlier in lines.indices where earlier < later && lines[earlier].isPrinted(with: lines[later]) {
                if let shared = sharedWords(lines[earlier], lines[later]) {
                    faults.append(Fault(
                        kind: .repeatsALine, place: lines[later].place,
                        reason: "repeats \(shared.sorted().joined(separator: ", ")) of \(lines[earlier].place)"))
                }
            }
        }
        return faults
    }

    /// The words two lines share when they share more than half the words of a wording, or nil.
    private static func sharedWords(_ first: PlacedLine, _ second: PlacedLine) -> Set<String>? {
        for one in first.texts.map(words) {
            for other in second.texts.map(words) {
                let shared = one.intersection(other)
                if !shared.isEmpty, isMoreThanHalf(shared.count, of: one.count) || isMoreThanHalf(shared.count, of: other.count) {
                    return shared
                }
            }
        }
        return nil
    }

    /// The shortest word that counts: shorter ones (articles, prepositions) carry no meaning.
    static let minimumWordLength = 4

    /// A share of the words of a wording is a repeat when it is more than half of them.
    private static func isMoreThanHalf(_ shared: Int, of total: Int) -> Bool { shared * 2 > total }

    /// The distinct words of `minimumWordLength` letters or more outside the slots, lowercased.
    static func words(_ wording: String) -> Set<String> {
        var words: Set<String> = []
        for piece in SlotText.pieces(of: wording) ?? [] {
            guard case .text(let text) = piece else { continue }
            for case .word(let word) in SlotText.tokens(of: text) where word.count >= minimumWordLength {
                words.insert(word.lowercased())
            }
        }
        return words
    }
}

/// A norm named by the CV must be on its market's list, with the same id and title.
enum NormCheck {
    static func fault(of norm: NormRef, at index: Int, market: Market, lists: [NormList]) -> Fault? {
        let listed = lists.contains { list in
            list.market == market && list.list == norm.list
                && list.entries.contains { $0.id == norm.id && $0.title == norm.title }
        }
        guard !listed else { return nil }
        return Fault(
            kind: .normNotOnList, place: "norms[\(index)]",
            reason: "\(norm.id) \"\(norm.title)\" is not on the \(market.rawValue) list \(norm.list)")
    }
}
