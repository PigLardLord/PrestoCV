import TradeCVs

// MARK: - What the interview gives

/// What the answers give: the trade's answers, which the filler fills the trade's CV with, and the person's own facts,
/// which go word for word into the CV's fields.
public struct CoachResult: Sendable, Equatable {
    /// With no trade, `trade` is empty: it matches no form, so no trade's lines are filled from these answers.
    public let answers: TradeAnswers
    public let facts: PersonFacts
    private let script: Script
    private let book: AnswerBook
    private let path: [Question]

    /// The qualities the person chose or wrote, each with the option it was; `answers` has their words alone.
    public var qualities: [Pick] { Reading(book: book, path: path).picks(.qualities) }

    /// The same result with each option picked in the words `words` gives for it: the CV's words, which can be of
    /// another language than those the person tapped (#968). An option it has no words for keeps the ones shown, and
    /// what the person wrote stays as written, or is left out when it says an option picked beside it again: "French"
    /// written next to "Francese" is no repeat until the CV is in English.
    public func worded(by words: (Choice) -> String?) -> CoachResult {
        var book = book
        for (id, answer) in book.answers {
            guard case .picks(let picks) = answer else { continue }
            let worded = picks.map { pick in
                guard case .option(let choice, _) = pick, let own = words(choice) else { return pick }
                return Pick.option(choice, label: own)
            }
            let options = Set(worded.compactMap { pick in
                if case .option(_, let label) = pick { Folding.folded(label) } else { nil }
            })
            book.keep(.picks(worded.filter { pick in
                guard case .ownWords(let words) = pick else { return true }
                return !options.contains(Folding.folded(words))
            }), for: id)
        }
        return CoachResult(script: script, book: book, path: path)
    }
}

/// What the person said about themselves, as given.
public struct PersonFacts: Sendable, Equatable {
    public let name: String?
    /// The role of the latest job: the trade's name the person picked, or their own words.
    public let role: String?
    /// The job the questions of the latest job built, nil when the person gave nothing of it: the job the trade's
    /// duties belong to, which an earlier job never stands in for.
    public let latestJob: Job?
    /// The earlier jobs, in the order given.
    public let earlierJobs: [Job]
    public let studies: [Study]
    public let languages: [SpokenLanguage]
    public let contacts: Contacts
    /// The legal qualifications the person said they hold, in the words the trade's files print and the order asked.
    public let qualifications: [String]

    /// The latest job first, then the earlier jobs in the order given.
    public var jobs: [Job] { (latestJob.map { [$0] } ?? []) + earlierJobs }

    public init(name: String?, role: String?, latestJob: Job?, earlierJobs: [Job], studies: [Study],
                languages: [SpokenLanguage], contacts: Contacts, qualifications: [String] = []) {
        self.name = name
        self.role = role
        self.latestJob = latestJob
        self.earlierJobs = earlierJobs
        self.studies = studies
        self.languages = languages
        self.contacts = contacts
        self.qualifications = qualifications
    }
}

/// A job, with only what the person gave.
public struct Job: Sendable, Equatable {
    public let role: String?
    public let company: String?
    public let city: String?
    public let start: Int?
    public let end: JobEnd
    /// What the person said of the work itself, each answer in their own words, in the order asked: the day, the tools
    /// (of the latest job) and what went well.
    public let work: [String]

    public init(role: String?, company: String?, city: String?, start: Int?, end: JobEnd, work: [String]) {
        self.role = role
        self.company = company
        self.city = city
        self.start = start
        self.end = end
        self.work = work
    }

    var isEmpty: Bool {
        role == nil && company == nil && city == nil && start == nil && end == .unknown && work.isEmpty
    }
}

/// How a job ends: still held, in a year, or ended in a year not given, which is never invented.
public enum JobEnd: Sendable, Equatable {
    case current
    case year(Int)
    case unknown
}

public struct Study: Sendable, Equatable {
    public let degree: String?
    public let school: String?
    /// The year the studies ended.
    public let year: Int?

    public init(degree: String?, school: String?, year: Int?) {
        self.degree = degree
        self.school = school
        self.year = year
    }
}

/// A language with its name, the words of the option picked or those the person wrote, and its level unless skipped.
public struct SpokenLanguage: Sendable, Equatable {
    public let name: String
    public let level: LanguageLevel?

    public init(name: String, level: LanguageLevel?) {
        self.name = name
        self.level = level
    }
}

public struct Contacts: Sendable, Equatable {
    public let phone: String?
    public let email: String?
    /// The town where the person lives.
    public let city: String?

    public init(phone: String?, email: String?, city: String?) {
        self.phone = phone
        self.email = email
        self.city = city
    }
}

// MARK: - Reading the result from the answers

extension CoachResult {
    /// The result of the answers on the path; the answers off it are not read.
    init(script: Script, book: AnswerBook, path: [Question]) {
        self.script = script
        self.book = book
        self.path = path
        let read = Reading(book: book, path: path)
        let role = read.role(in: script)
        let flags = path.compactMap { question in if case .flag(let token) = question.id, read[question.id] == .yes { token } else { nil } }
        let roles = path.compactMap { question in if case .role(let token) = question.id, read[question.id] == .yes { token } else { nil } }
        let employerType: [String] = if case .choice(.employerType(let token)) = read[.employerType] { [token] } else { [] }
        answers = TradeAnswers(
            trade: script.trade?.trade ?? "", gender: read.gender,
            band: read.number(.years).map(Seniority.band(forYears:)),
            slots: read.slots, flags: Set(flags), roles: Set(roles), employerTypes: Set(employerType),
            goals: read.words(.goals).map { [$0] } ?? [], qualities: read.picks(.qualities).map(\.text))
        facts = PersonFacts(
            name: read.words(.name), role: role, latestJob: read.latestJob(role: role), earlierJobs: read.earlierJobs,
            studies: [Study(degree: read.words(.degree), school: read.words(.school), year: read.number(.studyYear))]
                .filter { $0.degree != nil || $0.school != nil || $0.year != nil },
            languages: read.picks(.languages).map { pick in
                let level: LanguageLevel? = if let language = pick.language, case .choice(.level(let level)) = read[.languageLevel(language)] {
                    level
                } else {
                    nil
                }
                return SpokenLanguage(name: pick.text, level: level)
            },
            contacts: Contacts(phone: read.words(.phone), email: read.words(.email), city: read.words(.homeCity)),
            qualifications: flags.compactMap { script.trade?.qualificationNames[$0] }.uniqued)
    }
}

/// The answers of the questions on a path.
private struct Reading {
    let book: AnswerBook
    let path: [Question]
    let ids: Set<QuestionID>

    init(book: AnswerBook, path: [Question]) {
        self.book = book
        self.path = path
        ids = Set(path.map(\.id))
    }

    subscript(id: QuestionID) -> Answer? {
        ids.contains(id) ? book.answers[id] : nil
    }

    func words(_ id: QuestionID) -> String? { self[id]?.words }

    func number(_ id: QuestionID) -> Int? { self[id]?.number }

    func picks(_ id: QuestionID) -> [Pick] {
        if case .picks(let picks) = self[id] { picks } else { [] }
    }

    /// The question that says the role: the one asked in its place when a needed qualification is not held.
    var roleQuestion: QuestionID { ids.contains(.roleWithout) ? .roleWithout : .roleForm }

    /// The role as it reads in the CV: the name picked, or the person's words. Without a qualification the trade needs
    /// it is never that trade's name, even when the question asked in its place was skipped.
    func role(in script: Script) -> String? {
        let names = script.names(for: roleQuestion)
        return switch self[roleQuestion] {
        case .choice(.roleName(.masculine)): names?.gendered?.masculine
        case .choice(.roleName(.feminine)): names?.gendered?.feminine
        case .choice(.roleName(.shown)): names?.shown
        case let answer?: answer.words
        case nil: nil
        }
    }

    /// The gender of a name picked for the role, or the one the person gave when the role is in their own words.
    var gender: Gender? {
        switch (self[.roleWithout], self[.roleForm]) {
        case (.choice(.roleName(.masculine)), _): .masculine
        case (.choice(.roleName(.feminine)), _): .feminine
        case (_, .choice(.roleName(.masculine))): .masculine
        case (_, .choice(.roleName(.feminine))): .feminine
        default: if case .choice(.gender(let gender)) = self[.gender] { gender } else { nil }
        }
    }

    /// The slots answered: the generic ones and those of the trade, by the slot's name.
    var slots: [String: String] {
        var slots: [String: String] = [:]
        slots[GenericSlot.name.rawValue] = words(.name)
        slots[GenericSlot.years.rawValue] = words(.years)
        slots[GenericSlot.employer.rawValue] = words(.employer)
        for question in path {
            if case .slot(let token) = question.id { slots[token] = words(question.id) }
        }
        return slots
    }

    /// The latest job, unless the person gave nothing of it.
    func latestJob(role: String?) -> Job? {
        let end: JobEnd = if self[.stillThere] == .yes { .current } else { number(.endYear).map(JobEnd.year) ?? .unknown }
        let latest = Job(
            role: role, company: words(.employer), city: words(.jobCity), start: number(.startYear), end: end,
            work: [.jobTasks, .jobTools, .jobResult].compactMap(words))
        return latest.isEmpty ? nil : latest
    }

    /// The earlier jobs in the order given, each kept only when the person gave something of it.
    var earlierJobs: [Job] {
        (1...Script.maxEarlierJobs).filter { ids.contains(.earlierJob($0, .role)) }.map { block in
            Job(
                role: words(.earlierJob(block, .role)), company: words(.earlierJob(block, .company)),
                city: words(.earlierJob(block, .city)), start: number(.earlierJob(block, .from)),
                end: number(.earlierJob(block, .to)).map(JobEnd.year) ?? .unknown,
                work: [.earlierJob(block, .tasks), .earlierJob(block, .result)].compactMap(words))
        }.filter { !$0.isEmpty }
    }
}
