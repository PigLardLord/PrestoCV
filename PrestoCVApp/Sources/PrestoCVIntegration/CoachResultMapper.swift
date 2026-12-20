import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// The CV the coach makes of a finished session (ADR 0036, #874): the person's answers as the CV's content, and the
/// lines of their trade's form waiting in its draft as proposals.
///
/// - **The answers go word for word into their fields**, each marked `answered` in the draft: the name, the role as the
///   title, the contacts, the goal as the summary, the jobs (the latest first) with their periods, the studies, the
///   languages with their levels, and the qualities as skills. An answer a field of the CV cannot hold (an email or a
///   phone its rule refuses, a language with no level, a year no period can hold) is kept beside the CV, among the
///   texts not placed, never dropped.
/// - **The trade's lines are proposals, never content:** the form filled with the person's answers, its gaps kept
///   (`fill(_:answers:seed:gaps:)`), each line open under its place (the summary, the latest job, the skills) with its
///   line id, its source and the form's hash. A line that holds an answer is labelled as such and comes first; each
///   group keeps the form's order. The duties wait for the latest job: when the person gave nothing of it, they are not
///   proposed, and never under an earlier job.
/// - **The CV's id is the session's seed**, which picks the lines' wordings, so a resumed session proposes the same
///   lines.
/// - **The CV is one the save rule takes**, as the coach keeps every answer within the CV's limits (`AnswerLimits`),
///   with one exception: a session that gave the CV no content (every question skipped, or only the years and the
///   trade's questions answered) makes a CV `saveCheck()` refuses as `notEnoughContent`. For the caller that means
///   nothing to save yet, not a failure.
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
                       period: kept.period(of: job))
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
        sections.skills = result.answers.qualities.map { Skill(name: $0) }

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
        let proposals = form.map { Self.proposals(of: result, over: $0, seed: seed, latestJob: latestJob) }
        try cv.setDraft(DraftBlock(origins: Self.answered(cv), notPlaced: kept.beside, proposals: proposals ?? []))
        return cv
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
                       (.experienceLocation, !job.location.isEmpty), (.experiencePeriod, job.period != nil)]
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

    mutating func beside(_ text: String) {
        if let kept = NotPlacedText(text: text, heading: nil) { beside.append(kept) }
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
