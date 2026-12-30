import Foundation
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// The file of the coach's session closed halfway, schema 1 (R12): a DTO, apart from `PendingCoachSession`, with its
/// `schemaVersion` at the top level. It holds the language of the CV, that of the questions, the market (absent when
/// none speaks the CV's), the trade's id (absent for "Il mio mestiere non c'è"), the seed (the id of the CV the session
/// makes), when the session started and last changed in whole seconds, the answers by question and the questions
/// skipped. A text the person wrote before the CV changed its language says the one it is in (`language`, on the answer
/// or on the pick, absent for the CV's own). The form is not in it: the store reads the one the app bundles now. A
/// trade of the phrase bank is in it whole, as `bankTrade` in place of `trade`: the bank's files may not be on the
/// device when the person comes back, and the questions must be the same. With no trade it holds what the search had
/// typed (`searchedFor`, absent when nothing was), which the question on the role starts from when the person comes
/// back.
///
/// Decoding is strict: every field is required but the market, the two trades, `searchedFor` and the language of an
/// answer, no key is unknown, each text and list is capped, and every value reads (a market the app knows, a seed that
/// is an id, an answer of a known kind with the fields of its kind, a question answered or skipped once). An answer to
/// a question whose id this app does not know is not an error: an app update can change a trade's form, so the answer
/// is ignored.
struct CoachSessionFileV1: Codable, Equatable {
    static let version = 1
    /// The most answers and skipped questions a file holds: far more than the coach asks.
    static let maxEntries = 1_000
    /// The most picks of one answer.
    static let maxPicks = 100
    /// The longest question id and trade id, but the level of a language written in the person's words.
    static let maxIDCharacters = 300

    let schemaVersion: Int
    let language: String
    let questions: String
    let market: String?
    let trade: String?
    let bankTrade: StoredTrade?
    let searchedFor: String?
    let seed: String
    let started: Date
    let changed: Date
    let answers: [AnswerEntry]
    let skipped: [String]

    struct AnswerEntry: Codable, Equatable {
        let question: String
        let answer: StoredAnswer
        /// The language of the answer's text, when it is not the CV's; a pick says its own
        let language: String?

        private enum CodingKeys: String, CodingKey, CaseIterable { case question, answer, language }

        init(question: String, answer: StoredAnswer, language: String?) {
            self.question = question; self.answer = answer; self.language = language
        }

        init(from decoder: any Decoder) throws {
            try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
            let container = try decoder.container(keyedBy: CodingKeys.self)
            question = try container.decode(String.self, forKey: .question)
            answer = try container.decode(StoredAnswer.self, forKey: .answer)
            // A null is refused: an answer in the CV's language has one form, no key
            language = container.contains(.language) ? try container.decode(String.self, forKey: .language) : nil
        }
    }

    /// An answer: `text` for a text and for words of one's own, `choice` for a choice, `picks` for picks, nothing more
    /// for yes and no.
    struct StoredAnswer: Codable, Equatable {
        let kind: String
        let text: String?
        let choice: String?
        let picks: [StoredPick]?

        private enum CodingKeys: String, CodingKey, CaseIterable { case kind, text, choice, picks }

        init(kind: String, text: String?, choice: String?, picks: [StoredPick]?) {
            self.kind = kind; self.text = text; self.choice = choice; self.picks = picks
        }

        init(from decoder: any Decoder) throws {
            try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
            let container = try decoder.container(keyedBy: CodingKeys.self)
            kind = try container.decode(String.self, forKey: .kind)
            text = try container.decodeIfPresent(String.self, forKey: .text)
            choice = try container.decodeIfPresent(String.self, forKey: .choice)
            picks = try container.decodeIfPresent([StoredPick].self, forKey: .picks)
        }
    }

    /// A pick: an option with the words shown for it, or words of one's own, with their language when it is not the
    /// CV's.
    struct StoredPick: Codable, Equatable {
        let choice: String?
        let label: String?
        let ownWords: String?
        let language: String?

        private enum CodingKeys: String, CodingKey, CaseIterable { case choice, label, ownWords, language }

        init(choice: String?, label: String?, ownWords: String?, language: String?) {
            self.choice = choice; self.label = label; self.ownWords = ownWords; self.language = language
        }

        init(from decoder: any Decoder) throws {
            try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
            let container = try decoder.container(keyedBy: CodingKeys.self)
            choice = try container.decodeIfPresent(String.self, forKey: .choice)
            label = try container.decodeIfPresent(String.self, forKey: .label)
            ownWords = try container.decodeIfPresent(String.self, forKey: .ownWords)
            language = container.contains(.language) ? try container.decode(String.self, forKey: .language) : nil
        }
    }

    /// Why a file of this schema does not read, as the log names it: never a value of the file.
    enum Invalid: Error, Equatable {
        /// Not JSON, or no integer `schemaVersion` at the top level
        case noEnvelope
        /// JSON of another shape: a field missing or of another type, a key not known
        case notACoachFile
        /// A value that does not read: a language, a market, a seed, a time not in whole seconds, an answer, a cap
        case invalid
    }

    // MARK: Decoding

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case schemaVersion, language, questions, market, trade, bankTrade, searchedFor, seed, started, changed, answers
        case skipped
    }

    init(from decoder: any Decoder) throws {
        try Self.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        language = try container.decode(String.self, forKey: .language)
        questions = try container.decode(String.self, forKey: .questions)
        // A null is refused, as below: a language of no market has one form, no key
        market = container.contains(.market) ? try container.decode(String.self, forKey: .market) : nil
        trade = try container.decodeIfPresent(String.self, forKey: .trade)
        bankTrade = try container.decodeIfPresent(StoredTrade.self, forKey: .bankTrade)
        // A null is refused: nothing typed has one form, no key
        searchedFor = container.contains(.searchedFor) ? try container.decode(String.self, forKey: .searchedFor) : nil
        seed = try container.decode(String.self, forKey: .seed)
        started = try container.decode(Date.self, forKey: .started)
        changed = try container.decode(Date.self, forKey: .changed)
        answers = try container.decode([AnswerEntry].self, forKey: .answers)
        skipped = try container.decode([String].self, forKey: .skipped)
    }

    init(schemaVersion: Int, language: String, questions: String, market: String?, trade: String?,
         bankTrade: StoredTrade?, searchedFor: String?, seed: String, started: Date, changed: Date,
         answers: [AnswerEntry], skipped: [String]) {
        self.questions = questions; self.bankTrade = bankTrade; self.searchedFor = searchedFor
        self.schemaVersion = schemaVersion; self.language = language; self.market = market
        self.trade = trade; self.seed = seed
        self.started = started; self.changed = changed; self.answers = answers; self.skipped = skipped
    }

    /// Throws when the object holds a key that is not one of `known`.
    static func refuseUnknownKeys(in decoder: any Decoder, known: [String]) throws {
        let keys = try decoder.container(keyedBy: AnyKey.self).allKeys.map(\.stringValue)
        guard keys.allSatisfy(known.contains) else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath,
                                                                    debugDescription: "a key that is not known"))
        }
    }

    private struct AnyKey: CodingKey {
        let stringValue: String
        let intValue: Int? = nil
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    // MARK: Reading and writing

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    /// The file's contents, read the one strict way: the JSON, then every value.
    static func decode(_ data: Data) throws(Invalid) -> (file: CoachSessionFileV1, contents: Contents) {
        let file: CoachSessionFileV1
        do {
            file = try decoder().decode(CoachSessionFileV1.self, from: data)
        } catch {
            throw .notACoachFile
        }
        return (file, try file.contents())
    }

    /// What the file holds, in the coach's terms.
    struct Contents: Equatable {
        let language: DocumentLanguage
        let questions: DocumentLanguage
        /// Nil when no market speaks the language
        let market: Market?
        let trade: String?
        let bankTrade: TradeEntry?
        /// What the search had typed, empty when it was nothing or a trade was picked
        let searchedFor: String
        let seed: CVID
        let started: Date
        let changed: Date
        let answers: [QuestionID: Answer]
        /// The texts in another language than the CV's, by question
        let leftIn: [QuestionID: [String: DocumentLanguage]]
        let skipped: Set<QuestionID>
    }

    /// Every value read, or `invalid`. An answer or a skip of a question whose id this app does not know is left out.
    func contents() throws(Invalid) -> Contents {
        let market = market.flatMap(Market.init)
        guard schemaVersion == Self.version, let written = Self.language(language),
              let questions = Self.language(questions), (market == nil) == (self.market == nil),
              market.map({ $0.languageTag == language.prefix { $0 != "-" } }) ?? (trade == nil && bankTrade == nil),
              let uuid = UUID(uuidString: seed), uuid.uuidString == seed,
              trade.map(Self.isID) ?? true, trade == nil || bankTrade == nil,
              bankTrade?.isValid ?? true, isSearchedForValid,
              Self.isWholeSeconds(started), Self.isWholeSeconds(changed),
              answers.count <= Self.maxEntries, skipped.count <= Self.maxEntries,
              Set(answers.map(\.question)).count == answers.count, Set(skipped).count == skipped.count,
              Set(answers.map(\.question)).isDisjoint(with: skipped),
              (answers.map(\.question) + skipped).allSatisfy(Self.isQuestionID) else { throw .invalid }
        var read: [QuestionID: Answer] = [:]
        var leftIn: [QuestionID: [String: DocumentLanguage]] = [:]
        for entry in answers {
            let answer = try entry.answer.answer()
            let left = try entry.textsLeft(in: written)
            guard let id = QuestionID(stored: entry.question) else { continue }
            read[id] = answer
            if !left.isEmpty { leftIn[id] = left }
        }
        return Contents(language: written, questions: questions, market: market, trade: trade,
                        bankTrade: bankTrade?.entry, searchedFor: searchedFor ?? "", seed: CVID(uuid),
                        started: started, changed: changed, answers: read, leftIn: leftIn,
                        skipped: Set(skipped.compactMap(QuestionID.init(stored:))))
    }

    /// The language a tag names, when the tag is written the one way.
    static func language(_ tag: String) -> DocumentLanguage? {
        DocumentLanguage(tag).flatMap { $0.tag == tag ? $0 : nil }
    }

    /// Whether what the search had typed reads: only with no trade, and as the script holds it, trimmed, not empty and
    /// within the limits of an answer.
    private var isSearchedForValid: Bool {
        guard let searchedFor else { return true }
        return trade == nil && bankTrade == nil && !searchedFor.isEmpty
            && Script.searched(searchedFor) == searchedFor
    }

    /// Whether a text of an answer fits: as long as a text of the CV may be.
    static func fits(_ text: String) -> Bool { text.count <= CVLimits.maxTextCharacters }

    static func isID(_ text: String) -> Bool {
        !text.isEmpty && text.count <= maxIDCharacters && !text.contains(where: \.isNewline)
    }

    /// Whether a question's id reads: the level of a language written in the person's words names it with those words,
    /// which hold what any answer holds; every other id is short and on one line.
    private static func isQuestionID(_ text: String) -> Bool {
        guard text.hasPrefix(QuestionID.writtenLanguageLevel) else { return isID(text) }
        let words = String(text.dropFirst(QuestionID.writtenLanguageLevel.count))
        return !words.isEmpty && fits(words)
    }

    // MARK: From the session

    /// The file of a pending session: its times in whole seconds, its answers and skips in the order of their ids.
    init(_ pending: PendingCoachSession) {
        let script = pending.session.script
        self.init(
            schemaVersion: Self.version, language: pending.language.tag, questions: pending.questions.tag,
            market: pending.market?.rawValue,
            trade: pending.form?.cv.trade,
            bankTrade: pending.form == nil ? script.trade.map(StoredTrade.init) : nil,
            searchedFor: script.trade == nil && !script.searchedFor.isEmpty ? script.searchedFor : nil,
            seed: pending.seed.raw.uuidString, started: Self.wholeSeconds(pending.started),
            changed: Self.wholeSeconds(pending.changed),
            answers: pending.session.answers
                .map { id, answer in
                    let left = pending.leftIn[id] ?? [:]
                    let text: String? = switch answer {
                    case .text(let words), .ownWords(let words): words
                    case .yes, .no, .choice, .picks: nil
                    }
                    return AnswerEntry(
                        question: id.stored, answer: StoredAnswer(answer, leftIn: left),
                        language: text.flatMap { left[$0]?.tag })
                }
                .sorted { $0.question < $1.question },
            skipped: pending.session.skipped.map(\.stored).sorted())
    }

    /// Whether a time is in whole seconds: a decoder of one platform reads a fraction that another refuses.
    static func isWholeSeconds(_ date: Date) -> Bool { wholeSeconds(date) == date }

    static func wholeSeconds(_ date: Date) -> Date {
        Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
    }
}

// MARK: - Answers

extension CoachSessionFileV1.AnswerEntry {
    /// The texts of the answer in another language than that of a CV in `cv`. Only a text of the person's own names a
    /// language, and never the CV's.
    func textsLeft(in cv: DocumentLanguage) throws(CoachSessionFileV1.Invalid) -> [String: DocumentLanguage] {
        var left: [String: DocumentLanguage] = [:]
        let picks = (answer.picks ?? []).map { (words: $0.ownWords, language: $0.language) }
        for text in [(words: answer.text, language: language)] + picks {
            guard let tag = text.language else { continue }
            guard let words = text.words, let written = CoachSessionFileV1.language(tag),
                  written.primary != cv.primary else { throw .invalid }
            left[words] = written
        }
        return left
    }
}

extension CoachSessionFileV1.StoredAnswer {
    /// The answer with the texts of its picks in another language than the CV's.
    init(_ answer: Answer, leftIn: [String: DocumentLanguage]) {
        switch answer {
        case .text(let text): self.init(kind: "text", text: text, choice: nil, picks: nil)
        case .yes: self.init(kind: "yes", text: nil, choice: nil, picks: nil)
        case .no: self.init(kind: "no", text: nil, choice: nil, picks: nil)
        case .choice(let choice): self.init(kind: "choice", text: nil, choice: choice.stored, picks: nil)
        case .ownWords(let words): self.init(kind: "ownWords", text: words, choice: nil, picks: nil)
        case .picks(let picks):
            self.init(kind: "picks", text: nil, choice: nil, picks: picks.map { pick in
                CoachSessionFileV1.StoredPick(pick, leftIn: leftIn)
            })
        }
    }

    /// The answer, when its kind is known and it holds exactly the fields of its kind, each within the caps.
    func answer() throws(CoachSessionFileV1.Invalid) -> Answer {
        switch (kind, text, choice, picks) {
        case ("text", let text?, nil, nil) where CoachSessionFileV1.fits(text): return .text(text)
        case ("ownWords", let text?, nil, nil) where CoachSessionFileV1.fits(text): return .ownWords(text)
        case ("yes", nil, nil, nil): return .yes
        case ("no", nil, nil, nil): return .no
        case ("choice", nil, let stored?, nil):
            guard let choice = Choice(stored: stored) else { throw .invalid }
            return .choice(choice)
        case ("picks", nil, nil, let picks?) where picks.count <= CoachSessionFileV1.maxPicks:
            var read: [Pick] = []
            for pick in picks { read.append(try pick.pick()) }
            return .picks(read)
        default:
            throw .invalid
        }
    }
}

extension CoachSessionFileV1.StoredPick {
    init(_ pick: Pick, leftIn: [String: DocumentLanguage]) {
        switch pick {
        case .option(let choice, let label):
            self.init(choice: choice.stored, label: label, ownWords: nil, language: nil)
        case .ownWords(let words):
            self.init(choice: nil, label: nil, ownWords: words, language: leftIn[words]?.tag)
        }
    }

    func pick() throws(CoachSessionFileV1.Invalid) -> Pick {
        switch (choice, label, ownWords) {
        case (let stored?, let label?, nil) where CoachSessionFileV1.fits(label):
            guard let choice = Choice(stored: stored) else { throw .invalid }
            return .option(choice, label: label)
        case (nil, nil, let words?) where CoachSessionFileV1.fits(words): return .ownWords(words)
        default: throw .invalid
        }
    }
}

// MARK: - Ids as stored

extension QuestionID {
    /// The id as the file stores it, such as `name`, `flag:haccp`, `earlierJob:2:role` or `languageLevel:code:it`.
    var stored: String {
        switch self {
        case .name: "name"
        case .roleForm: "roleForm"
        case .roleWithout: "roleWithout"
        case .years: "years"
        case .employer: "employer"
        case .jobCity: "jobCity"
        case .startYear: "startYear"
        case .stillThere: "stillThere"
        case .endYear: "endYear"
        case .jobTasks: "jobTasks"
        case .jobTools: "jobTools"
        case .jobResult: "jobResult"
        case .employerType: "employerType"
        case .role(let token): "role:" + token
        case .flag(let token): "flag:" + token
        case .slot(let token): "slot:" + token
        case .earlierJobs: "earlierJobs"
        case .earlierJob(let block, let field): "earlierJob:\(block):\(field.rawValue)"
        case .anotherJob(let block): "anotherJob:\(block)"
        case .degree: "degree"
        case .school: "school"
        case .studyYear: "studyYear"
        case .languages: "languages"
        case .languageLevel(.code(let code)): "languageLevel:code:" + code
        case .languageLevel(.written(let words)): Self.writtenLanguageLevel + words
        case .qualities: "qualities"
        case .goals: "goals"
        case .gender: "gender"
        case .phone: "phone"
        case .email: "email"
        case .homeCity: "homeCity"
        }
    }

    /// The start of the id of a language's level, for a language written in the person's words.
    static let writtenLanguageLevel = "languageLevel:written:"

    /// The id a stored one names, or nil for one this app does not know.
    init?(stored: String) {
        guard let colon = stored.firstIndex(of: ":") else {
            guard let id = Self.plain.first(where: { $0.stored == stored }) else { return nil }
            self = id
            return
        }
        let head = stored[..<colon], rest = String(stored[stored.index(after: colon)...])
        let pair = rest.firstIndex(of: ":").map { (String(rest[..<$0]), String(rest[rest.index(after: $0)...])) }
        switch head {
        case "role": self = .role(rest)
        case "flag": self = .flag(rest)
        case "slot": self = .slot(rest)
        case "anotherJob":
            guard let block = Int(rest) else { return nil }
            self = .anotherJob(block)
        case "earlierJob":
            guard let (block, field) = pair, let number = Int(block), let field = JobField(rawValue: field) else {
                return nil
            }
            self = .earlierJob(number, field)
        case "languageLevel":
            switch pair {
            case ("code", let code)?: self = .languageLevel(.code(code))
            case ("written", let words)?: self = .languageLevel(.written(words))
            default: return nil
            }
        default: return nil
        }
    }

    /// The ids that carry no value.
    private static let plain: [QuestionID] = [
        .name, .roleForm, .roleWithout, .years, .employer, .jobCity, .startYear, .stillThere, .endYear, .jobTasks,
        .jobTools, .jobResult, .employerType, .earlierJobs, .degree, .school, .studyYear, .languages, .qualities,
        .goals, .gender, .phone, .email, .homeCity,
    ]
}

extension Choice {
    /// The choice as the file stores it, such as `roleName:feminine`, `employerType:canteen` or `level:b2`.
    var stored: String {
        switch self {
        case .roleName(let name): "roleName:" + name.rawValue
        case .employerType(let token): "employerType:" + token
        case .anotherPlace: "anotherPlace"
        case .language(let code): "language:" + code
        case .level(let level): "level:" + level.rawValue
        case .quality(let token): "quality:" + token
        case .gender(let gender): "gender:" + gender.rawValue
        }
    }

    /// The choice a stored one names, or nil when it names none.
    init?(stored: String) {
        let parts = stored.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 else {
            guard stored == "anotherPlace" else { return nil }
            self = .anotherPlace
            return
        }
        switch parts[0] {
        case "roleName": guard let name = RoleName(rawValue: parts[1]) else { return nil }; self = .roleName(name)
        case "employerType": self = .employerType(parts[1])
        case "language": self = .language(parts[1])
        case "level": guard let level = LanguageLevel(rawValue: parts[1]) else { return nil }; self = .level(level)
        case "quality": self = .quality(parts[1])
        case "gender": guard let gender = Gender(rawValue: parts[1]) else { return nil }; self = .gender(gender)
        default: return nil
        }
    }
}
