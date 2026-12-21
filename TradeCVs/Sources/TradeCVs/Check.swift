import Foundation

// MARK: - The norms of a market

/// The norms a market recognises, from an official list: a CV may name only norms that are on its market's list.
public struct NormList: Sendable, Equatable {
    public let market: Market
    public let list: String
    /// The day the list was read from its official source.
    public let date: String
    public let entries: [NormEntry]

    public init(market: Market, list: String, date: String, entries: [NormEntry]) {
        self.market = market
        self.list = list
        self.date = date
        self.entries = entries
    }

    /// Reads a list as JSON. An unknown key or a missing field fails, with the path of the field. So does a date that is not
    /// a real day written `yyyy-mm-dd`, an entry whose address is not `https` or whose title is empty, and an id that repeats.
    public static func decoded(from json: Data) throws(FormError) -> NormList {
        try strictlyDecoded(NormList.self, from: json)
    }
}

/// One norm of a list: its id, its official title, the official page that shows it, and the short citation a CV names it
/// by.
public struct NormEntry: Sendable, Equatable {
    public let id: String
    public let title: String
    /// The official page of the norm, an `https` address.
    public let url: String
    /// How the norm is cited in its market, such as "D.Lgs. 81/2008": the name a CV shows. A CV cannot name an entry
    /// that has none.
    public let name: String?

    public init(id: String, title: String, url: String, name: String?) {
        self.id = id
        self.title = title
        self.url = url
        self.name = name
    }
}

extension NormList: Decodable {
    enum Keys: String, CodingKey, CaseIterable {
        case market, list, date, entries
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: Keys.self)
        let date = try container.decode(String.self, forKey: .date)
        let entries = try container.decode([NormEntry].self, forKey: .entries)
        self.init(
            market: try container.decode(Market.self, forKey: .market),
            list: try container.decode(String.self, forKey: .list),
            date: date,
            entries: entries)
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
        case id, title, url, name
    }

    /// `name` may be left out; when given, it is not blank.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: Keys.self)
        let title = try container.decode(String.self, forKey: .title)
        let url = try container.decode(String.self, forKey: .url)
        let name = try container.decodeIfPresent(String.self, forKey: .name)
        if let name, name.allSatisfy(\.isWhitespace) {
            throw DecodingError.dataCorruptedError(forKey: .name, in: container, debugDescription: "the name is blank")
        }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .title, in: container, debugDescription: "the title is empty")
        }
        guard url.hasPrefix("https://"), url.count > "https://".count else {
            throw DecodingError.dataCorruptedError(
                forKey: .url, in: container, debugDescription: "the address must start with https://")
        }
        self.init(id: try container.decode(String.self, forKey: .id), title: title, url: url, name: name)
    }
}

// MARK: - Faults

/// Something in a trade's CV that must not ship, or, for a warning, that a person should look at.
public struct Fault: Sendable, Equatable {
    public enum Kind: String, Sendable, Equatable, CaseIterable {
        /// A digit, or a capitalised word inside a sentence, outside a slot, not a declared acronym and not a licence
        /// category after the market's word for a licence: a fact only the person can state.
        case statesAFact
        /// A line that repeats more than half the words of another line printed with it.
        case repeatsALine
        /// A norm that is not on its market's list, by id and title.
        case normNotOnList
        /// A line with gendered wordings only: a person who gives no gender never reads it (a warning).
        case onlyGendered
        /// A condition or a slot the vocabulary does not declare, or a wording that cannot be read: a brace left open,
        /// an empty or nested slot, or a number slot not written `{slot|one|other}`.
        case undeclaredToken
        /// A summary sentence or a role with fewer than three different wordings for one of its readers: the neutral
        /// wordings for a person who gave no gender, the masculine and feminine pairs, if it has any, for one who
        /// did.
        case tooFewWordings
        /// A core summary sentence or role with more than one wording for a reader: a core line reads the same in every
        /// CV.
        case tooManyWordings
        /// A skill that is not one neutral short name, or a name of the trade that is not short: over
        /// `ShortName.longest` characters, with a slot, or written as a sentence or a list.
        case notAShortName
        /// More core lines in a section than the filler prints there (`PrintLimits`).
        case tooManyCoreLines
        /// A section whose core lines fill what the filler prints, so that no place is left for the one duty of a
        /// level that an experienced or senior person is always given (#507).
        case levelDutyDoesNotFit
        /// A summary sentence or a role whose wording holds a second sentence: the filler's caps count lines, so each
        /// line is one sentence.
        case notOneSentence
        /// A name of the job at a workplace that is the trade's own name for every reader: it changes nothing (#858).
        case sameAsTheTrade
    }

    public let kind: Kind
    /// Where the fault is: `roles.r2`, `summary.junior.s1`, `norms[0]`, `names.aliases[1]`.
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
/// The names of the trade are checked for facts and length; then the names of the job at each workplace, as the
/// trade's and against the vocabulary and the trade's names; each line for its tokens, its wordings and the facts it
/// states; then every two lines printed together for repeated words; then the core lines of each section against what
/// the section prints; then each norm against its market's list and the vocabulary.
public func faults(of cv: TradeCV, norms: [NormList]) -> [Fault] {
    let check = LineCheck(cv: cv)
    let lines = PlacedLine.all(of: cv)
    let faultsOfNames = check.faultsOfNames() + check.faultsOfRoleNames()
    let faultsOfEachLine = lines.flatMap(check.faults)
    let faultsOfRepeats = RepeatCheck.faults(among: lines)
    let faultsOfCore = CoreCheck.faults(of: cv)
    let faultsOfNorms = cv.norms.enumerated().flatMap { index, norm in
        [NormCheck.fault(of: norm, at: index, market: cv.market, lists: norms), check.undeclaredToken(of: norm, at: index)]
            .compactMap { $0 }
    }
    return faultsOfNames + faultsOfEachLine + faultsOfRepeats + faultsOfCore + faultsOfNorms
}

/// A line with the place it has in the CV, whether it is a skill, and, for a summary sentence, its band.
struct PlacedLine {
    let place: String
    let line: Line
    let band: Band?
    let isSkill: Bool

    static func all(of cv: TradeCV) -> [PlacedLine] {
        cv.summary.flatMap { band in
            band.sentences.map {
                PlacedLine(place: "summary.\(band.band.rawValue).\($0.id)", line: $0, band: band.band, isSkill: false)
            }
        } + cv.roles.map { PlacedLine(place: "roles.\($0.id)", line: $0, band: nil, isSkill: false) }
            + cv.skills.map { PlacedLine(place: "skills.\($0.id)", line: $0, band: nil, isSkill: true) }
    }

    /// The conditions the line prints under: its own, and for a summary sentence the band it belongs to.
    var conditions: [Requirement] {
        line.requires + (band.map { [Requirement(.band, $0.rawValue, negated: false)] } ?? [])
    }

    /// Whether one person can get both lines: no condition of one is the negation of a condition of the other, and
    /// the two do not need two different bands, since a person has one, or two different one workplaces (`only:`).
    func isPrinted(with other: PlacedLine) -> Bool {
        !conditions.contains { mine in
            other.conditions.contains { theirs in
                guard mine.kind == theirs.kind else { return false }
                if mine.token == theirs.token { return mine.negated != theirs.negated }
                return (mine.kind == .band || mine.kind == .only) && !mine.negated && !theirs.negated
            }
        }
    }

    var texts: [String] { line.forms.flatMap(\.texts) }
}

/// The checks of one line on its own.
struct LineCheck {
    let cv: TradeCV

    func faults(of placed: PlacedLine) -> [Fault] {
        let wordings = placed.isSkill ? [notOneShortName(placed)] : [wordingCount(placed), notOneSentence(placed)]
        return (wordings + [undeclaredToken(placed), onlyGendered(placed), statedFact(placed)]).compactMap { $0 }
    }

    /// The names of the trade: each a short name, with no fact. Each starts like a sentence, so its first capital is
    /// allowed.
    func faultsOfNames() -> [Fault] {
        let gendered = cv.names.gendered.map {
            [("names.masculine", $0.masculine), ("names.feminine", $0.feminine)]
        } ?? []
        let named = [("names.shown", cv.names.shown)] + gendered
            + cv.names.aliases.enumerated().map { ("names.aliases[\($0.offset)]", $0.element) }
        return named.flatMap(faults(at:name:))
    }

    /// The names of the job at each workplace, by employer type in order (#858): the employer type is one of the
    /// vocabulary's; each name is short and states no fact, as the trade's names; and the names differ from the
    /// trade's for at least one reader, or they would change nothing.
    func faultsOfRoleNames() -> [Fault] {
        cv.roleNames.sorted { $0.key < $1.key }.flatMap { type, role in
            let place = "roleNames.\(type)"
            let undeclared = cv.vocabulary.employerTypes.contains(type) ? nil : Fault(
                kind: .undeclaredToken, place: place, reason: "the employer type \(type) is not in the vocabulary")
            let gendered = role.gendered.map {
                [(place + ".masculine", $0.masculine), (place + ".feminine", $0.feminine)]
            } ?? []
            let names = ([(place + ".shown", role.shown)] + gendered).flatMap(faults(at:name:))
            let readers: [Gender?] = [nil] + Gender.allCases.map { $0 }
            let same = !readers.allSatisfy { role.name(for: $0) == cv.names.title(for: $0) } ? nil : Fault(
                kind: .sameAsTheTrade, place: place,
                reason: "the job is named as the trade for every reader, which changes nothing: leave the employer "
                    + "type out of roleNames")
            return [undeclared].compactMap { $0 } + names + [same].compactMap { $0 }
        }
    }

    /// A name shown on its own starts like a sentence, so its first capital is allowed: it is short and states no fact.
    private func faults(at place: String, name: String) -> [Fault] {
        [
            ShortName.problem(of: name).map { Fault(kind: .notAShortName, place: place, reason: $0) },
            fact(in: name).map { Fault(kind: .statesAFact, place: place, reason: $0) },
        ].compactMap { $0 }
    }

    /// The fewest different wordings of a summary sentence or a role for each of its readers: the seed of each person
    /// picks one, so that two people of a trade read different lines (#507). A person who gave a gender reads the
    /// masculine and feminine pairs of a line that has some, a person who gave none the neutral wordings, so each kind
    /// the line has needs three, a pair counting as one. A core line instead reads the same in every CV (#507: a
    /// recruiter reads the core duties of the trade in one wording): at most one neutral wording and one pair.
    static let fewestWordings = 3

    /// A skill is one neutral short name, shown as a chip (#813): no wording to pick, no gender, no sentence.
    private func notOneShortName(_ placed: PlacedLine) -> Fault? {
        guard placed.line.forms.count == 1, case .neutral(let name) = placed.line.forms[0] else {
            return Fault(
                kind: .notAShortName, place: placed.place,
                reason: "a skill is one neutral short name, it has \(placed.line.forms.count) wordings or a gendered one")
        }
        return ShortName.problem(of: name).map { Fault(kind: .notAShortName, place: placed.place, reason: $0) }
    }

    private func wordingCount(_ placed: PlacedLine) -> Fault? {
        let forms = placed.line.forms
        let neutral = Set(forms.filter { !$0.isGendered }.map(\.texts)).count
        let pairs = Set(forms.filter(\.isGendered).map(\.texts)).count
        // A man reads the masculine texts of the pairs, a woman the feminine ones: each reader's distinct texts count,
        // not the distinct pairs (three pairs may share one masculine text).
        let masculine = Set(forms.compactMap { form -> String? in
            if case .gendered(let text, _) = form { text } else { nil }
        }).count
        let feminine = Set(forms.compactMap { form -> String? in
            if case .gendered(_, let text) = form { text } else { nil }
        }).count
        let counted = "it has \(neutral) neutral and \(pairs) \(pairs == 1 ? "pair" : "pairs"), "
            + "\(masculine) masculine and \(feminine) feminine texts"
        if placed.line.core {
            guard neutral > 1 || pairs > 1 else { return nil }
            return Fault(
                kind: .tooManyWordings, place: placed.place,
                reason: "a core line reads the same in every CV, one wording for each reader: \(counted)")
        }
        let fewNeutral = (neutral > 0 || pairs == 0) && neutral < Self.fewestWordings
        let fewPairs = pairs > 0 && (masculine < Self.fewestWordings || feminine < Self.fewestWordings)
        guard fewNeutral || fewPairs else { return nil }
        return Fault(
            kind: .tooFewWordings, place: placed.place,
            reason: "the line needs three different wordings for each reader, neutral ones and, when it has any, "
                + "masculine and feminine pairs: \(counted)")
    }

    /// A summary sentence or a role is one sentence: the filler's caps count lines (#813).
    private func notOneSentence(_ placed: PlacedLine) -> Fault? {
        guard let text = placed.texts.first(where: SentenceScan.holdsASecondSentence) else { return nil }
        return Fault(
            kind: .notOneSentence, place: placed.place,
            reason: "\"\(text)\" holds a second sentence: write one sentence a line, and abbreviations in full")
    }

    private func undeclaredToken(_ placed: PlacedLine) -> Fault? {
        let vocabulary = cv.vocabulary
        var problems = undeclared(placed.line.requires)
        for text in placed.texts {
            if SlotText.pieces(of: text) == nil {
                problems.append(
                    "\"\(text)\" cannot be read: a brace is left open, a slot is empty or nested, or a number slot "
                        + "is not written {slot|one|other} with one word for each noun")
            }
            for slot in SlotText.slots(of: text) where !vocabulary.slots.contains(slot) {
                problems.append("the slot {\(slot)} is not in the vocabulary")
            }
        }
        guard !problems.isEmpty else { return nil }
        return Fault(kind: .undeclaredToken, place: placed.place, reason: problems.joined(separator: "; "))
    }

    /// A norm's conditions are tokens of the vocabulary, as a line's are.
    func undeclaredToken(of norm: NormRef, at index: Int) -> Fault? {
        let problems = undeclared(norm.requires)
        guard !problems.isEmpty else { return nil }
        return Fault(kind: .undeclaredToken, place: "norms[\(index)]", reason: problems.joined(separator: "; "))
    }

    private func undeclared(_ requires: [Requirement]) -> [String] {
        requires.filter { !declared($0.kind).contains($0.token) }.map { "the condition \($0.written) is not in the vocabulary" }
    }

    /// The tokens of a kind: the vocabulary's, or the three bands, which every trade has.
    private func declared(_ kind: Requirement.Kind) -> [String] {
        switch kind {
        case .flag: cv.vocabulary.flags
        case .role: cv.vocabulary.roles
        case .had, .only: cv.vocabulary.employerTypes
        case .band: Band.allCases.map(\.rawValue)
        }
    }

    private func onlyGendered(_ placed: PlacedLine) -> Fault? {
        guard !placed.line.forms.isEmpty, placed.line.forms.allSatisfy(\.isGendered) else { return nil }
        return Fault(
            kind: .onlyGendered, place: placed.place,
            reason: "every wording has a gender: a person who gives none never reads this line")
    }

    private func statedFact(_ placed: PlacedLine) -> Fault? {
        for text in placed.texts {
            if let reason = fact(in: text) {
                return Fault(kind: .statesAFact, place: placed.place, reason: reason)
            }
        }
        return nil
    }

    private func fact(in text: String) -> String? {
        let acronyms = Set(cv.vocabulary.acronyms)
        guard let fact = FactScan.firstFact(
            in: text, capitalsAreFacts: cv.market != .germany, acronyms: acronyms,
            licence: LicenceCategories.words(of: cv.market))
        else { return nil }
        return "\"\(fact)\" in \"\(text)\" is a fact only the person can state: make it a slot, or declare it among the "
            + "acronyms if it is one of the trade's"
    }
}

/// A name shown on its own, as a chip or in a list: a skill, a name of the trade.
enum ShortName {
    /// The most characters of a short name: a chip on a phone's width.
    static let longest = 48

    /// Why a name is not short, or nil: blank, a slot, too long, or written as a sentence or a list.
    static func problem(of name: String) -> String? {
        if name.allSatisfy(\.isWhitespace) { return "the name is blank" }
        if name.contains("{") || name.contains("}") { return "\"\(name)\" has a slot: a short name holds no answer" }
        if name.count > longest { return "\"\(name)\" has \(name.count) characters, a short name at most \(longest)" }
        if name.contains(where: { ".,;:".contains($0) }) {
            return "\"\(name)\" reads as a sentence or a list: a short name names one thing, with no . , ; or :"
        }
        return nil
    }
}

/// The core lines of a section must all fit in what the filler prints there, or a core line would never be printed.
enum CoreCheck {
    static func faults(of cv: TradeCV) -> [Fault] {
        let sections = cv.summary.map { ("summary.\($0.band.rawValue)", $0.sentences, PrintLimits.summary) }
            + [("roles", cv.roles, PrintLimits.roles), ("skills", cv.skills, PrintLimits.skills)]
        return sections.compactMap { place, lines, limit in
            let core = lines.filter(\.core).count
            guard core > limit else { return levelFault(place: place, lines: lines, limit: limit) }
            return Fault(
                kind: .tooManyCoreLines, place: place, reason: "\(core) core lines, and the section prints at most \(limit)")
        }
    }

    /// The filler keeps one duty of the person's level after the core lines: with the core filling the section, a band
    /// that has such a duty (and no core line of its own) would never be given one.
    private static func levelFault(place: String, lines: [Line], limit: Int) -> Fault? {
        guard lines.filter(\.core).count == limit else { return nil }
        let bands = Band.allCases.filter { band in
            let ofTheBand = lines.filter { line in
                line.requires.contains { $0.kind == .band && !$0.negated && $0.token == band.rawValue }
            }
            return !ofTheBand.isEmpty && ofTheBand.allSatisfy { !$0.core }
        }
        guard !bands.isEmpty else { return nil }
        return Fault(
            kind: .levelDutyDoesNotFit, place: place,
            reason: "\(limit) core lines fill the section, which leaves no place for the duty of the level "
                + "\(bands.map(\.rawValue).joined(separator: ", ")) the filler always keeps")
    }
}

/// Facts outside the slots of a wording: a digit, or a capitalised word that does not start a sentence and is not one of
/// the trade's declared acronyms. The nouns of a number slot are words of the wording, never at a sentence's start. A
/// driving-licence category after the market's word for a licence is no fact (`LicenceCategories`).
enum FactScan {
    /// The first fact of a wording, or nil. A wording that cannot be read has none: its token check fails instead.
    static func firstFact(
        in wording: String, capitalsAreFacts: Bool, acronyms: Set<String>, licence: LicenceWords?
    ) -> String? {
        guard let pieces = SlotText.pieces(of: wording) else { return nil }
        var startsASentence = true
        for piece in pieces {
            switch piece {
            case .slot:
                startsASentence = false
            case .counted(_, let one, let other):
                for noun in [one, other] where !acronyms.contains(noun) {
                    if isFact(noun, capitalsAreFacts: capitalsAreFacts, startsASentence: false) { return noun }
                }
                startsASentence = false
            case .text(let text):
                for token in SlotText.tokens(of: LicenceCategories.blanked(in: text, licence: licence)) {
                    switch token {
                    case .number(let digit):
                        return String(digit)
                    case .word(let word):
                        if !acronyms.contains(word), isFact(word, capitalsAreFacts: capitalsAreFacts, startsASentence: startsASentence) {
                            return word
                        }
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

/// How a market writes a driving licence before its categories (#857): its words for a licence, in lower case, and its
/// word for "and" between two categories. A word matches in lower case or with a capital first letter only: written in
/// capitals («PATENTE C») it is no licence word, and the category stays a fact.
struct LicenceWords: Equatable {
    let licence: Set<String>
    let conjunction: String

    /// Whether `word` is a word for a licence, in lower case or with a capital first letter, never in capitals.
    func isLicence(_ word: String) -> Bool { licence.contains(word.prefix(1).lowercased() + word.dropFirst()) }
}

/// The driving-licence categories a recruiter filters on, as in «Patente C e CE» (#857). Right after the market's word
/// for a licence a category is no fact; anywhere else it is one, as any capital or digit is.
enum LicenceCategories {
    /// The categories of Directive 2006/126/EC, the same in every market of the Union.
    static let all: Set<String> = [
        "AM", "A1", "A2", "A", "B1", "B", "BE", "C1", "C1E", "C", "CE", "D1", "D1E", "D", "DE",
    ]

    /// How the market writes a licence before its categories, or nil for a market whose job ads have not been read for
    /// it yet: there every category stays a fact. An entry comes from the market's own job ads, never from a
    /// translation.
    static func words(of market: Market) -> LicenceWords? {
        switch market {
        case .italy: LicenceWords(licence: ["patente", "patenti"], conjunction: "e")
        case .germany, .unitedKingdom, .ireland, .spain, .france, .portugal: nil
        }
    }

    /// `text` with each category that follows a licence word written over with spaces, so that the fact scan reads only
    /// the rest: the category right after the word and its spaces, then each one joined to the one before by a comma, a
    /// slash or the market's "and". A category is a whole run of letters and digits.
    static func blanked(in text: String, licence: LicenceWords?) -> String {
        guard let licence else { return text }
        var characters = Array(text)
        var index = 0
        while index < characters.count {
            let end = runEnd(in: characters, from: index)
            guard end > index else {
                index += 1
                continue
            }
            let word = String(characters[index..<end])
            index = end
            guard licence.isLicence(word) else { continue }
            var start = spacesEnd(in: characters, from: end)
            while let categoryEnd = endOfCategory(in: characters, from: start) {
                characters.replaceSubrange(start..<categoryEnd, with: repeatElement(" ", count: categoryEnd - start))
                guard let next = joined(in: characters, after: categoryEnd, by: licence.conjunction) else { break }
                start = next
            }
        }
        return String(characters)
    }

    /// The end of the category that starts at `start`, or nil when the run of letters and digits there is none.
    private static func endOfCategory(in characters: [Character], from start: Int) -> Int? {
        let end = runEnd(in: characters, from: start)
        return all.contains(String(characters[start..<end])) ? end : nil
    }

    /// Where the next category starts after one that ends at `end`: past a comma, a slash or the word for "and", and
    /// the spaces around it; nil when nothing joins one.
    private static func joined(in characters: [Character], after end: Int, by conjunction: String) -> Int? {
        let start = spacesEnd(in: characters, from: end)
        // Read through a slice, empty at the end of the text: a category that ends the line is followed by nothing.
        if let mark = characters[start...].first, mark == "," || mark == "/" {
            return spacesEnd(in: characters, from: start + 1)
        }
        let wordEnd = runEnd(in: characters, from: start)
        return String(characters[start..<wordEnd]) == conjunction ? spacesEnd(in: characters, from: wordEnd) : nil
    }

    /// The end of the run of letters and digits that starts at `start`; `start` when there is none.
    private static func runEnd(in characters: [Character], from start: Int) -> Int {
        var end = start
        while end < characters.count, characters[end].isLetter || characters[end].isNumber { end += 1 }
        return end
    }

    /// The end of the spaces that start at `start`; `start` when there are none.
    private static func spacesEnd(in characters: [Character], from start: Int) -> Int {
        var end = start
        while end < characters.count, characters[end] == " " { end += 1 }
        return end
    }
}

/// Where a wording starts a second sentence.
enum SentenceScan {
    /// Whether a word with a capital, or a slot, follows a full stop, an exclamation mark, a question mark or a line
    /// break. An abbreviation before a capitalised word reads as a sentence end too, so abbreviations are written in
    /// full. A wording that cannot be read holds none: its token check fails instead.
    static func holdsASecondSentence(_ wording: String) -> Bool {
        guard let pieces = SlotText.pieces(of: wording) else { return false }
        var afterAnEnd = false
        for piece in pieces {
            switch piece {
            case .slot, .counted:
                if afterAnEnd { return true }
            case .text(let text):
                for token in SlotText.tokens(of: text) {
                    switch token {
                    case .sentenceEnd:
                        afterAnEnd = true
                    case .word(let word):
                        if afterAnEnd, word.first?.isUppercase == true { return true }
                        afterAnEnd = false
                    case .number:
                        afterAnEnd = false
                    }
                }
            }
        }
        return false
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

/// A norm named by the CV must be on its market's list, with the same id and title, and with the short name the list
/// gives it.
enum NormCheck {
    static func fault(of norm: NormRef, at index: Int, market: Market, lists: [NormList]) -> Fault? {
        let entries = lists.filter { $0.market == market && $0.list == norm.list }.flatMap(\.entries)
        guard let entry = entries.first(where: { $0.id == norm.id && $0.title == norm.title }) else {
            return Fault(
                kind: .normNotOnList, place: "norms[\(index)]",
                reason: "\(norm.id) \"\(norm.title)\" is not on the \(market.rawValue) list \(norm.list)")
        }
        guard let name = entry.name else {
            return Fault(
                kind: .normNotOnList, place: "norms[\(index)]",
                reason: "\(norm.id) has no short name on the \(market.rawValue) list \(norm.list): give the entry its name")
        }
        guard name == norm.name else {
            return Fault(
                kind: .normNotOnList, place: "norms[\(index)]",
                reason: "\(norm.id) is named \"\(norm.name)\", and the list names it \"\(name)\"")
        }
        return nil
    }
}
