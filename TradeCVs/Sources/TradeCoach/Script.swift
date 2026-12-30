import TradeCVs

// MARK: - The script of an interview

/// The questions of one interview: the generic questions, in code, and the questions of the trade's vocabulary, in the
/// order of the coach analysis (2.2). With no trade ("Il mio mestiere non c'è", 2.8) the role is an open question and
/// the trade's own questions are not asked. The questions that follow an answer (the end year, the earlier jobs, the
/// levels of the languages, the gender) are made when the path is worked out from the answers.
public struct Script: Sendable, Equatable {
    /// The most earlier jobs asked: the last one asks no "Ancora un lavoro?".
    public static let maxEarlierJobs = 10
    /// The years in the trade a person may answer.
    static let yearsInTrade = 0...60
    /// The range of a slot of the trade answered by a number.
    static let slotNumbers = 0...999
    /// The qualities offered (board CoachDomande): precision, reliability, team work, calm in emergencies, autonomy.
    static let qualityTokens = ["precision", "reliability", "teamwork", "calm-in-emergencies", "autonomy"]
    /// At most three qualities (decisions:41).
    static let maxQualities = 3

    /// The trade's form; nil for "Il mio mestiere non c'è" and for a trade of the phrase bank.
    public let form: TradeCV?
    /// The trade the person picked; nil for "Il mio mestiere non c'è".
    public let trade: TradeEntry?
    /// The tokens of the form's vocabulary that the coach has no metadata for and so does not ask, each named by its kind
    /// (`flag x`, `slot y`) and sorted.
    public let unasked: [String]
    /// What the search had typed when it found no trade: the open role question starts from it.
    public let searchedFor: String
    /// The questions up to the trade's own: the name, the role, the qualifications of a trade of the phrase bank, the
    /// latest job and a form's vocabulary.
    let opening: [Question]
    /// The questions after the gender's place: the contacts.
    let contacts: [Question]
    let languageOptions: [Choice]
    /// Whether the gender is asked when the role is in the person's own words: the trade has a gendered wording.
    let asksGender: Bool

    /// The codes of the languages a script offers the person among those they speak: the languages of `tags`, each
    /// once, that of `first` before the others, which keep their order. A region is no language of its own.
    public static func languages(_ tags: [String], first: String) -> [String] {
        ([first] + tags).map { String($0.prefix { $0 != "-" }) }.uniqued
    }

    /// The script of a trade, asking each token of its vocabulary that `kinds` knows. `languages` are the codes offered
    /// among the languages the person speaks, in order (`languages(_:first:)`).
    public init(form: TradeCV, languages: [String], kinds: TokenKinds = .standard) {
        let vocabulary = form.vocabulary
        var trade: [Question] = []
        let employerTypes = vocabulary.employerTypes.uniqued
        if !employerTypes.isEmpty {
            let options = employerTypes.map(Choice.employerType) + [.anotherPlace]
            trade.append(Question(id: .employerType, kind: .pick(options: options, allowsOwn: false), askedWhen: .always))
        }
        trade += vocabulary.roles.uniqued.map { Question(id: .role($0), kind: .yesNo, askedWhen: .always) }
        let flags = vocabulary.flags.uniqued
        trade += flags.filter { kinds.flags[$0] != nil }
            .map { Question(id: .flag($0), kind: .yesNo, askedWhen: .always) }
        let tradeSlots = vocabulary.slots.uniqued.filter { GenericSlot(rawValue: $0) == nil }
        trade += tradeSlots.compactMap { slot in
            kinds.slots[slot].map { Question(id: .slot(slot), kind: $0.questionKind, askedWhen: .always) }
        }
        let unasked = flags.filter { kinds.flags[$0] == nil }.map { "flag " + $0 }
            + tradeSlots.filter { kinds.slots[$0] == nil }.map { "slot " + $0 }
        self.init(
            form: form, trade: TradeEntry(form), role: Self.role(among: form.names), vocabulary: trade,
            asksGender: form.hasGenderedWordings, languages: languages, unasked: unasked.sorted())
    }

    /// The script of a trade of the phrase bank (ADR 0047): right after the role, each qualification of the trade that
    /// `kinds` knows, as a yes or no, since the answers say which lines the person is offered. `languages` are the
    /// codes offered among the languages, in order. The gender is not asked: a name picked for the role says it, and
    /// the lines are neutral without it.
    ///
    /// Who does not hold a qualification the trade needs is asked for the qualifications of the close trade, whose lines
    /// they are offered; before them, who picked the trade's name is asked which job the CV names, since it cannot name
    /// that one. A need `kinds` does not know is not asked, so nobody is said to lack it.
    public init(trade: TradeEntry, languages: [String], kinds: TokenKinds = .standard) {
        func questions(_ tokens: [String], _ askedWhen: Condition) -> [Question] {
            tokens.filter { kinds.flags[$0] != nil }
                .map { Question(id: .flag($0), kind: .yesNo, askedWhen: askedWhen) }
        }
        let own = trade.qualifications
        let others = (trade.close?.qualifications ?? []).filter { !own.contains($0) }
        let instead = Question(
            id: .roleWithout, kind: (trade.close?.names).map { Self.role(among: Self.offered($0)) } ?? .open,
            askedWhen: .pickedNotHeld(trade.needs))
        self.init(
            form: nil, trade: trade, role: Self.role(among: Self.offered(trade.names)),
            qualifications: questions(own, .always) + [instead] + questions(others, .notHeld(trade.needs)),
            languages: languages,
            unasked: (own + others).filter { kinds.flags[$0] == nil }.map { "flag " + $0 }.sorted())
    }

    /// The names whose words the options of a question read: the close trade's for the job named without a needed
    /// qualification, the trade's for any other; nil with no trade.
    public func names(for question: QuestionID) -> TradeNames? {
        question == .roleWithout ? trade?.close?.names : trade?.names
    }

    /// The names of a trade of the bank as options: one name when a man and a woman are called the same.
    static func offered(_ names: TradeNames) -> TradeNames {
        guard let gendered = names.gendered, gendered.masculine == gendered.feminine else { return names }
        return TradeNames(shown: gendered.masculine, aliases: names.aliases)
    }

    /// The role, picked among the names of a trade or in the person's own words.
    private static func role(among names: TradeNames) -> QuestionKind {
        let options: [Choice] = names.gendered == nil
            ? [.roleName(.shown)] : [.roleName(.masculine), .roleName(.feminine)]
        return .pick(options: options, allowsOwn: true)
    }

    /// The script of "Il mio mestiere non c'è": the role is the open question "Che lavoro fai?", which starts from what
    /// the search had typed, cut to what one answer holds: the search's field has no limit.
    public static func withoutForm(searchedFor text: String, languages: [String]) -> Script {
        Script(role: .open, languages: languages, searchedFor: searched(text))
    }

    /// Whether this script asks about the trade of `before`: the same of the list, in whatever language its names are,
    /// or one that is not in it, with the same words or with none, which name no other.
    public func isOfTheSameTrade(as before: Script) -> Bool {
        trade?.trade == before.trade?.trade && (searchedFor.isEmpty || searchedFor == before.searchedFor)
    }

    /// What a script keeps of the words the search had typed.
    public static func searched(_ text: String) -> String { cut(text.trimmed).trimmed }

    /// The start of `text` that fits in one answer, cut between two characters.
    private static func cut(_ text: String) -> String {
        var bytes = 0
        return String(text.prefix(AnswerLimits.maxCharacters).prefix { character in
            bytes += character.utf8.count
            return bytes <= AnswerLimits.maxBytes
        })
    }

    private init(
        form: TradeCV? = nil, trade: TradeEntry? = nil, role: QuestionKind, qualifications: [Question] = [],
        vocabulary: [Question] = [], asksGender: Bool = false, languages: [String], searchedFor: String = "",
        unasked: [String] = []
    ) {
        self.form = form
        self.trade = trade
        self.unasked = unasked
        self.searchedFor = searchedFor
        self.asksGender = asksGender
        languageOptions = languages.map(Choice.language)
        opening = [
            Question(id: .name, kind: .open, askedWhen: .always),
            Question(id: .roleForm, kind: role, askedWhen: .always),
        ] + qualifications + [
            Question(id: .years, kind: .number(Self.yearsInTrade), askedWhen: .always),
            // Skipping the employer still asks the town and the start year (2.4), so they are always asked.
            Question(id: .employer, kind: .open, askedWhen: .always),
            Question(id: .jobCity, kind: .open, askedWhen: .always),
            Question(id: .startYear, kind: .year, askedWhen: .always),
            Question(id: .stillThere, kind: .yesNo, askedWhen: .always),
            Question(id: .endYear, kind: .year, askedWhen: .no(.stillThere)),
            Question(id: .jobTasks, kind: .open, askedWhen: .always),
            Question(id: .jobTools, kind: .open, askedWhen: .always),
            Question(id: .jobResult, kind: .open, askedWhen: .always),
        ] + vocabulary
        contacts = [
            Question(id: .phone, kind: .open, askedWhen: .always),
            Question(id: .email, kind: .open, askedWhen: .always),
            Question(id: .homeCity, kind: .open, askedWhen: .always),
        ]
    }

    // MARK: The path

    /// The questions asked with these answers, in order: each question whose condition the answers before it meet.
    func path(_ book: AnswerBook) -> [Question] {
        var path = Path(book: book)
        path.add(opening)
        path.add(Question(id: .earlierJobs, kind: .yesNo, askedWhen: .always))
        for block in 1...Self.maxEarlierJobs {
            guard path.add(Self.earlierJob(block)) else { break }
        }
        path.add([
            Question(id: .degree, kind: .open, askedWhen: .always),
            Question(id: .school, kind: .open, askedWhen: .always),
            Question(id: .studyYear, kind: .year, askedWhen: .always),
            Question(id: .languages, kind: .multiPick(options: languageOptions, max: nil, allowsOwn: true), askedWhen: .always),
        ])
        let levels = LanguageLevel.allCases.map(Choice.level)
        path.add(book.languages.map { language in
            Question(id: .languageLevel(language), kind: .pick(options: levels, allowsOwn: false), askedWhen: .languagePicked(language))
        })
        let qualities = Self.qualityTokens.map(Choice.quality)
        path.add([
            Question(id: .qualities, kind: .multiPick(options: qualities, max: Self.maxQualities, allowsOwn: true), askedWhen: .always),
            Question(id: .goals, kind: .open, askedWhen: .always),
        ])
        if asksGender {
            let genders: [Choice] = [.gender(.masculine), .gender(.feminine)]
            path.add(Question(id: .gender, kind: .pick(options: genders, allowsOwn: false), askedWhen: .ownWords(.roleForm)))
        }
        path.add(contacts)
        return path.questions
    }

    /// The questions of the earlier job of that number: its fields, then whether there is another, unless it is the last.
    static func earlierJob(_ block: Int) -> [Question] {
        let condition: Condition = block == 1 ? .yes(.earlierJobs) : .yes(.anotherJob(block - 1))
        let fields = JobField.allCases.map { Question(id: .earlierJob(block, $0), kind: $0.kind, askedWhen: condition) }
        guard block < maxEarlierJobs else { return fields }
        return fields + [Question(id: .anotherJob(block), kind: .yesNo, askedWhen: condition)]
    }
}

/// A path being worked out: the questions so far, and the answers their conditions read.
private struct Path {
    let book: AnswerBook
    var questions: [Question] = []
    var ids: Set<QuestionID> = []

    init(book: AnswerBook) {
        self.book = book
    }

    /// Adds the question when the answers meet its condition; whether it did.
    @discardableResult
    mutating func add(_ question: Question) -> Bool {
        guard book.meets(question.askedWhen, onPath: ids) else { return false }
        questions.append(question)
        ids.insert(question.id)
        return true
    }

    /// Adds each question the answers meet the condition of; whether the first was added.
    @discardableResult
    mutating func add(_ questions: [Question]) -> Bool {
        var first: Bool?
        for question in questions {
            let added = add(question)
            first = first ?? added
        }
        return first ?? false
    }
}

extension TradeCV {
    /// Whether the person's gender changes the CV: the trade has a name for a man and one for a woman, or a line with a
    /// masculine and a feminine wording.
    var hasGenderedWordings: Bool {
        if names.gendered != nil { return true }
        let lines = summary.flatMap(\.sentences) + roles + skills
        return lines.contains { line in
            line.forms.contains { if case .gendered = $0 { true } else { false } }
        }
    }
}

extension Array where Element: Hashable {
    /// The elements in order, each once.
    var uniqued: [Element] {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}
