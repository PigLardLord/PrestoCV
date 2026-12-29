import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// The CV the coach makes of a finished session (ADR 0036, #874): the person's answers as the CV's content, and the
/// lines of their trade's form waiting in its draft as proposals.
///
/// - **The answers go word for word into their fields**, each marked `answered` in the draft: the name, the role as the
///   title, the contacts, the goal as the summary, the jobs (the latest first) with their periods and what the person
///   said of the work as the description, one answer after the other, the studies, the languages with their levels, and
///   the qualities as skills.
/// - **No answer is lost:** once the fields and the proposals are made, every answer of the session that none of them
///   holds word for word (as a field of one line reads it, `TextRules.singleLine`) is kept beside the CV, once, among
///   the texts not placed: an answer a field cannot hold (an email or a phone its rule refuses, a language with no
///   level, a year no period can hold, an answer on the work that a full description has no room for), and one only a
///   line of the trade holds when no proposal holds that line (the years in the trade, an answer to a question of the
///   trade, when the filler keeps none of their lines or the duties wait for a latest job the person did not give).
/// - **The trade's lines are proposals, never content:** the form filled with the person's answers, its gaps kept
///   (`fill(_:answers:seed:gaps:)`), each line open under its place (the summary, the latest job, the skills) with its
///   line id, its source and the form's hash. A line that holds an answer is labelled as such and comes first; each
///   group keeps the form's order. The duties wait for the latest job: when the person gave nothing of it, they are not
///   proposed, and never under an earlier job.
/// - **The CV's id is the session's seed**, which picks the lines' wordings, so a resumed session proposes the same
///   lines.
/// - **The CV is one the save rule takes**, as the coach keeps every answer within the CV's limits (`AnswerLimits`) and
///   an answer beside the CV is written there once and in no field, with one exception: a session that gave the CV no
///   content (every question skipped, or only the years and the trade's questions answered) makes a CV `saveCheck()`
///   refuses as `notEnoughContent`. For the caller that means nothing to save yet, not a failure.
///
/// Nothing here prints: the export reads only the content (`CVToDocumentMapper`), so an open proposal or a gap never
/// reaches the PDF.
public struct CoachResultMapper: Sendable {
    public init() {}

    /// The CV of `result`. `form` is the trade's form the session ran over, nil for a person whose trade is not in the
    /// list; `seed` is the id the session gave the CV when it started.
    ///
    /// Throws the reason the CV refused the draft made for it (`CV.setDraft(_:)`): the marks and places come from the
    /// CV's own entries and each line is proposed once, so no input is known to do it, but a CV without its draft would
    /// lose the proposals and the marks of the answers, so the caller keeps the session and makes no CV.
    public func cv(from result: CoachResult, form: TradeForm?, seed: CVID) throws(DraftError) -> CV {
        var kept = KeptAnswers()
        let facts = result.facts
        var sections = CVSections()
        sections.experiences = facts.jobs.map { job in
            Experience(role: job.role ?? "", company: job.company ?? "", location: job.city ?? "",
                       period: kept.period(of: job), description: kept.description(of: job))
        }
        sections.education = facts.studies.map { study in
            Education(degree: study.degree ?? "", school: study.school ?? "",
                      period: kept.period(ofStudyIn: study.year))
        }
        sections.languages = facts.languages.compactMap { language in
            guard let level = language.level.flatMap({ LanguageProficiency(rawValue: $0.rawValue) }) else {
                kept.beside(language.name)
                return nil
            }
            return LanguageSkill(language: language.name, proficiency: level)
        }
        sections.skills = (facts.qualifications + result.answers.qualities).map { Skill(name: $0) }

        var cv = CV(id: seed)
        cv.setPersonalDetails(PersonalDetails(
            fullName: facts.name ?? "", professionalTitle: facts.role ?? "",
            email: kept.field(facts.contacts.email, EmailAddress.init),
            phone: kept.field(facts.contacts.phone, PhoneNumber.init),
            location: facts.contacts.city ?? "", summary: result.answers.goals.joined(separator: "\n")))
        cv.setSections(sections)
        // The duties go under the job the latest job's questions built, the first of the jobs: with none, an earlier
        // job is first, and a duty of the trade the person does now would sit under work they did before.
        let latestJob = facts.latestJob == nil ? nil : cv.sections.experiences.first?.id
        let proposals = form.map { Self.proposals(of: result, over: $0, seed: seed, latestJob: latestJob) } ?? []
        // Last, whatever left an answer out of the fields and the proposals, it is kept beside the CV
        kept.besideUnless(heldIn: Self.held(in: cv, proposals: proposals).union(kept.described), Self.words(of: result))
        try cv.setDraft(DraftBlock(origins: Self.answered(cv), notPlaced: kept.beside, proposals: proposals))
        return cv
    }

    // MARK: Every answer kept

    /// Every text of the session, in the order of the questions: the person's words, and the numbers and years as
    /// digits. The answers to the slots are among them: the years in the trade, which no field holds, and the answers
    /// to the questions of the trade.
    private static func words(of result: CoachResult) -> [String] {
        let facts = result.facts, slots = result.answers.slots
        let generic = GenericSlot.allCases.map(\.rawValue)
        var words = [facts.name, facts.role].compactMap { $0 } + generic.compactMap { slots[$0] }
        words += slots.keys.filter { !generic.contains($0) }.sorted().compactMap { slots[$0] }
        for job in facts.jobs {
            words += [job.role, job.company, job.city, job.start.map { String($0) }].compactMap { $0 }
            if case .year(let year) = job.end { words.append(String(year)) }
            words += job.work
        }
        for study in facts.studies {
            words += [study.degree, study.school, study.year.map { String($0) }].compactMap { $0 }
        }
        words += facts.languages.map(\.name) + result.answers.qualities + result.answers.goals
        return words + [facts.contacts.phone, facts.contacts.email, facts.contacts.city].compactMap { $0 }
    }

    /// Every text the CV holds of the session, as a field of one line reads it: the texts of the fields the mapper
    /// writes, the years of their periods, and the answers in the proposals. The answers in the jobs' descriptions,
    /// which hold several, are in `KeptAnswers.described`.
    private static func held(in cv: CV, proposals: [LineProposal]) -> Set<String> {
        let personal = cv.personal, sections = cv.sections
        func years(_ period: Period?) -> [String] {
            guard let period else { return [] }
            let end: [String] = if case .date(let date) = period.end { [String(date.year)] } else { [] }
            return [String(period.start.year)] + end
        }
        var texts = [personal.fullName, personal.professionalTitle, personal.location, personal.summary]
            + [personal.email?.value, personal.phone?.value].compactMap { $0 }
        texts += sections.experiences.flatMap { [$0.role, $0.company, $0.location] + years($0.period) }
        texts += sections.education.flatMap { [$0.degree, $0.school] + years($0.period) }
        texts += sections.languages.map(\.language) + sections.skills.map(\.name)
        texts += proposals.flatMap(\.pieces).compactMap { piece in
            if case .answer(_, let value) = piece { value } else { nil }
        }
        return Set(texts.map(TextRules.singleLine))
    }

    // MARK: The answers

    /// Every value the coach wrote, marked as answered: each one written is a person's answer.
    private static func answered(_ cv: CV) -> [ValuePlace: ValueOrigin] {
        var places: [ValuePlace] = PersonalField.allCases.filter { field in
            switch field {
            case .fullName: !cv.personal.fullName.isEmpty
            case .professionalTitle: !cv.personal.professionalTitle.isEmpty
            case .email: cv.personal.email != nil
            case .phone: cv.personal.phone != nil
            case .location: !cv.personal.location.isEmpty
            case .website: false
            case .summary: !cv.personal.summary.isEmpty
            }
        }.map(ValuePlace.personal)
        for job in cv.sections.experiences {
            guard let id = job.id else { continue }
            places += [(EntryField.experienceRole, !job.role.isEmpty), (.experienceCompany, !job.company.isEmpty),
                       (.experienceLocation, !job.location.isEmpty), (.experiencePeriod, job.period != nil),
                       (.experienceDescription, !job.description.isEmpty)]
                .filter(\.1).map { .entry($0.0, id) }
        }
        for study in cv.sections.education {
            guard let id = study.id else { continue }
            places += [(EntryField.educationDegree, !study.degree.isEmpty), (.educationSchool, !study.school.isEmpty),
                       (.educationPeriod, study.period != nil)]
                .filter(\.1).map { .entry($0.0, id) }
        }
        for language in cv.sections.languages {
            guard let id = language.id else { continue }
            places += [.entry(.languageName, id), .entry(.languageProficiency, id)]
        }
        places += cv.sections.skills.compactMap { $0.id.map { .entry(.skillName, $0) } }
        return Dictionary(places.map { ($0, .answered) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: The trade's lines

    /// The lines of `form` filled with the person's answers, as open proposals: those that hold an answer first.
    private static func proposals(of result: CoachResult, over form: TradeForm, seed: CVID,
                                  latestJob: EntryID?) -> [LineProposal] {
        let filled = fill(form.cv, answers: result.answers, seed: seed.raw.uuidString, gaps: .kept)
        let lines = form.cv.summary.flatMap(\.sentences) + form.cv.roles + form.cv.skills
        let sources = Dictionary(lines.map { ($0.id, $0.source) }, uniquingKeysWith: { first, _ in first })
        let placed: [(FilledLine, ProposalPlace)] = filled.summary.map { ($0, .summary) }
            + (latestJob.map { job in filled.roles.map { ($0, .experience(job)) } } ?? [])
            + filled.skills.map { ($0, .skills) }
        var seen: Set<String> = []
        let proposals = placed.compactMap { line, place -> LineProposal? in
            guard seen.insert(line.id).inserted, let id = LineID(line.id), let source = sources[line.id],
                  let tradeLine = TradeLine(id: id, source: source) else { return nil }
            let pieces = line.pieces.compactMap(ProposalPiece.init)
            let holdsAnswer = pieces.contains { if case .answer = $0 { true } else { false } }
            return LineProposal(line: tradeLine, form: form.hash, place: place, pieces: pieces,
                                label: holdsAnswer ? .fromAnswers : .typicalOfTheTrade)
        }
        return proposals.filter { $0.label == .fromAnswers } + proposals.filter { $0.label == .typicalOfTheTrade }
    }
}

// MARK: - What the fields cannot hold

/// The answers no field of the CV can hold, kept as texts beside it, in the order they were met.
private struct KeptAnswers {
    private(set) var beside: [NotPlacedText] = []
    /// The answers the jobs' descriptions hold, as a field of one line reads them (`TextRules.singleLine`).
    private(set) var described: Set<String> = []

    mutating func beside(_ text: String) {
        if let kept = NotPlacedText(text: text, heading: nil) { beside.append(kept) }
    }

    /// Keeps beside the CV each of `answers` that neither `held` nor the texts already beside it hold word for word
    /// (`TextRules.singleLine`), once, in their order.
    mutating func besideUnless(heldIn held: Set<String>, _ answers: [String]) {
        var held = held.union(beside.map { TextRules.singleLine($0.text) })
        for answer in answers where held.insert(TextRules.singleLine(answer)).inserted { beside(answer) }
    }

    /// The answer as the field's value, or nil with the answer kept beside the CV when the field's rule refuses it.
    mutating func field<Value>(_ answer: String?, _ make: (String) -> Value?) -> Value? {
        guard let answer else { return nil }
        guard let value = make(answer) else {
            beside(answer)
            return nil
        }
        return value
    }

    /// The job's description: what the person said of the work, each answer on lines of its own, in the order given. An
    /// answer the text has no room for is left out whole, and is then kept beside the CV.
    mutating func description(of job: Job) -> String {
        var text = ""
        for answer in job.work {
            let longer = text.isEmpty ? answer : text + "\n" + answer
            guard longer.count <= CVLimits.maxTextCharacters,
                  longer.utf8.count <= CVLimits.maxTextBytes else { continue }
            text = longer
            described.insert(TextRules.singleLine(answer))
        }
        return text
    }

    /// The job's period: from its start to its end, still running, or ended at a year not given. A year no period can
    /// hold (an end with no start) is kept beside the CV; a job still running with no start has no period.
    mutating func period(of job: Job) -> Period? {
        let end: (year: Int, month: Int?)? = if case .year(let year) = job.end { (year, nil) } else { nil }
        do throws(PeriodError) {
            return try Period.make(start: job.start.map { ($0, nil) }, end: end, current: job.end == .current)
        } catch {
            for year in [job.start, end?.year].compactMap({ $0 }) { beside(String(year)) }
            return nil
        }
    }

    /// The period of a study finished in `year`, which prints as that year.
    mutating func period(ofStudyIn year: Int?) -> Period? {
        guard let year else { return nil }
        guard let date = PartialDate(year: year), let period = Period(start: date, end: .unknown) else {
            beside(String(year))
            return nil
        }
        return period
    }
}

private extension ProposalPiece {
    /// The piece of a filled wording as the draft stores it; nil for words that are empty.
    init?(_ piece: FilledLine.Piece) {
        switch piece {
        case .text(let words):
            guard !words.isEmpty else { return nil }
            self = .text(words)
        case .answer(let slot, let value): self = .answer(LineSlot(slot), value)
        case .gap(let slot): self = .gap(LineSlot(slot))
        }
    }
}

private extension LineSlot {
    init(_ slot: FilledLine.Slot) {
        switch slot {
        case .plain(let token): self = .plain(token)
        case .counted(let token, let one, let other): self = .counted(token, one: one, other: other)
        }
    }
}
