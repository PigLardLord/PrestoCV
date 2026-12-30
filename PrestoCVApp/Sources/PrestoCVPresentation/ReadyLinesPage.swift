// What the card of the ready lines and their page show (#720), worked out from the lines: the views word it (R13).
internal import PrestoCVDomain

/// How far the person is with the lines, in words and never as a bar: nobody should take all of them.
public enum ReadyLinesProgress: Hashable, Sendable {
    case noneTicked
    case inTheCV(Int)
    /// This many lines wait for a value, and none is in the CV.
    case waiting(Int)
    case both(inTheCV: Int, waiting: Int)

    init(_ count: ReadyLinesCount) {
        self = switch (count.inTheCV, count.waiting) {
        case (0, 0): .noneTicked
        case (let taken, 0): .inTheCV(taken)
        case (0, let waiting): .waiting(waiting)
        case (let taken, let waiting): .both(inTheCV: taken, waiting: waiting)
        }
    }
}

/// The card under the person's own in the editor, which opens the page.
public struct ReadyLinesCard: Hashable, Sendable {
    /// How many lines there are; nil while none can be listed: a qualification is asked first, or the duties wait for
    /// the CV's first job.
    public let offered: Int?
    public let progress: ReadyLinesProgress
}

/// The lines that go in one place of the CV, as the page shows them: a few, until the person asks for all. Those that
/// ask for a qualification the person lacks come first, and all show: the page's warning counts them once in the CV.
public struct ReadyLinesSection: Hashable, Sendable, Identifiable {
    public enum Kind: Hashable, Sendable, CaseIterable {
        case summary, experience, skills
    }

    public let id: Kind
    /// The lines that ask for a qualification the person lacks, those written for the bank, and those of the CV the
    /// bank offers no more.
    public let curated: [ReadyLineRow]
    /// The lines of the public databases, under them.
    public let open: [ReadyLineRow]
    /// How many lines the page does not show.
    public let more: Int
    public let inTheCV: Int
    /// All the lines of the section, those not shown too.
    public let total: Int

    /// Whether a small heading stands between the two: it says where the lines after it come from.
    public var headsTheOpenLines: Bool { !curated.isEmpty && !open.isEmpty }

    /// How many lines of `kind` show at first: fewer when they all come from the public databases, longer to read.
    static func first(of kind: Kind, onlyOpen: Bool) -> Int {
        switch kind {
        case .summary: 3
        case .experience: onlyOpen ? 4 : 6
        case .skills: onlyOpen ? 3 : 6
        }
    }

    /// - Parameter lacking: The lines that ask for a qualification the person lacks.
    init(_ kind: Kind, rows: [ReadyLineRow], lacking: Set<LineID>, showsAll: Bool) {
        // By their ids: a line that waited for a value stays where it is once it is in the CV
        let toCheck = rows.filter { lacking.contains($0.id.line) }.sorted { $0.id.line.value < $1.id.line.value }
        let others = rows.filter { !lacking.contains($0.id.line) }
        let isOpen = { (row: ReadyLineRow) in row.source?.isCurated == false }
        let first = Self.first(of: kind, onlyOpen: !others.isEmpty && others.allSatisfy(isOpen))
        // A line taken that is offered no more is listed last: with the curated ones it would hide behind the open ones
        let sorted = others.filter { !isOpen($0) } + others.filter(isOpen)
        let shown = showsAll ? sorted[...] : sorted.prefix(max(0, first - toCheck.count))
        id = kind
        curated = toCheck + shown.filter { !isOpen($0) }
        open = shown.filter(isOpen)
        more = others.count - shown.count
        inTheCV = rows.count { $0.standing == .inTheCV }
        total = rows.count
    }
}

/// What the page's bar says under its title.
public enum ReadyLinesBarLine: Hashable, Sendable {
    /// The person's text is on its way to the store, or it or an answer on a qualification cannot be stored.
    case saving(SaveStatus)
    /// All is stored: how far the person is.
    case progress(ReadyLinesProgress)
}

/// A value of the person that a line waits for: the question that asks it and how it is written.
public struct ReadyLineField: Hashable, Sendable, Identifiable {
    /// The gap's token.
    public let id: String
    /// The question's key in the catalog; nil for a gap that has no question of its own.
    public let question: String?
    public let isNumber: Bool

    init(token: String) {
        id = token
        // The slots every trade may have are asked with the coach's own questions
        let isGeneric = ["name", "years", "employer"].contains(token)
        question = isGeneric ? "coach.question." + token : nil
        isNumber = token == "years"
    }

    /// The largest number a line takes, as the coach's.
    private static let numbers = 1...999

    /// Whether `value` can fill the gap.
    func takes(_ value: String) -> Bool {
        let words = value.split(whereSeparator: \.isWhitespace)
        guard isNumber else { return !words.isEmpty }
        return words.count == 1 && Int(words[0]).map(Self.numbers.contains) == true
    }
}

/// Where VoiceOver goes once a change was undone, since the button that undid it goes away.
public enum ReadyLinesSpot: Hashable, Sendable {
    case line(ReadyLineID)
    /// The page's title: the line that changed is not on the screen.
    case title
}

/// A job the duties can go in.
public struct ReadyLinesJob: Hashable, Sendable, Identifiable {
    public let id: RowID
    /// Whose job it is: the company, with the role before it where two jobs share it; nil while both are blank.
    public let name: String?
    /// The years of the job, where another one has the same name; nil when it gives none.
    public let years: EntryYears?
}

/// When the lines are read again: the CV opened, or has another job for the duties or another language.
public struct ReadyLinesOccasion: Hashable, Sendable {
    let isOpen: Bool
    let job: RowID?
    let language: String?
}

extension ReadyLineRow {
    /// Whether the line shows as a chip among others: a skill, short, with no value to write.
    public var showsAsAChip: Bool { place == .skills && !hasGap }

    /// The values the line waits for, once each, in the order of the line.
    public var fields: [ReadyLineField] {
        var tokens: [String] = []
        for case .gap(let token, _) in pieces where !tokens.contains(token) { tokens.append(token) }
        return tokens.map(ReadyLineField.init(token:))
    }
}

extension ReadyLinesViewModel {
    public var progress: ReadyLinesProgress { ReadyLinesProgress(count) }

    public var barLine: ReadyLinesBarLine {
        guard editor.saveStatus == .saved else { return .saving(editor.saveStatus) }
        return hasAnUnkeptAnswer ? .saving(.failed) : .progress(progress)
    }

    /// The card in the editor; nil while there is nothing to offer, and once the person closed it.
    public var card: ReadyLinesCard? { isCardClosed ? nil : offeredCard }

    /// Whether the editor's menu leads to the page: while the card does not, once the person closed it or because there
    /// is nothing new to offer, and the page has something to show.
    public var isInTheMenu: Bool {
        guard card == nil else { return false }
        if case .lines(let heading) = status, heading.isInAnotherLanguage, !rows.isEmpty { return true }
        return offeredCard != nil || !answers.isEmpty
    }

    private var offeredCard: ReadyLinesCard? {
        let offered = count.offered
        return switch status {
        case .loading, .none: nil
        case .asksQualification: ReadyLinesCard(offered: nil, progress: progress)
        case .lines(let heading):
            heading.isInAnotherLanguage || (offered == 0 && !heading.needsAJob) ? nil
                : ReadyLinesCard(offered: offered == 0 ? nil : offered, progress: progress)
        }
    }

    /// The lines by the place they go in, in the order of the CV. The jobs' section is there with no line while the
    /// duties wait for the first job.
    public var sections: [ReadyLinesSection] {
        let rows = rows, lacking = linesLackingAQualification
        return ReadyLinesSection.Kind.allCases.compactMap { kind in
            let own = rows.filter { $0.section == kind }
            guard !own.isEmpty || (kind == .experience && needsAJob) else { return nil }
            return ReadyLinesSection(kind, rows: own, lacking: lacking, showsAll: whole.contains(kind))
        }
    }

    /// Whether the duties wait for the CV's first job.
    public var needsAJob: Bool {
        if case .lines(let heading) = status { heading.needsAJob } else { false }
    }

    /// Whether any line was written for the bank.
    public var hasCuratedLines: Bool { rows.contains { $0.source?.isCurated == true } }

    /// Whether any line was translated by a machine.
    public var hasMachineTranslations: Bool { rows.contains { $0.source?.isMachineTranslated == true } }

    /// The public databases the lines come from, each once: their credits.
    public var credits: [ReadyLineRow.Source.Origin] {
        let origins = Set(rows.compactMap(\.source).filter { !$0.isCurated }.map(\.origin))
        return ReadyLineRow.Source.Origin.allCases.filter(origins.contains)
    }

    /// The jobs to choose from, in the CV's order.
    public var jobs: [ReadyLinesJob] {
        let named = editor.form.experiences.map { row in
            (row: row.id, role: Self.shown(row.role), company: Self.shown(row.company), years: row.summary.years)
        }
        let jobs = named.map { job -> (row: RowID, name: String?, years: EntryYears?) in
            guard let company = job.company else { return (job.row, job.role, job.years) }
            let isShared = named.count { $0.company == company } > 1
            let parts = isShared ? [job.role, company] : [company]
            return (job.row, parts.compactMap(\.self).joined(separator: ", "), job.years)
        }
        return jobs.map { job in
            let isTold = jobs.count { $0.name == job.name } == 1
            return ReadyLinesJob(id: job.row, name: job.name, years: isTold ? nil : job.years)
        }
    }

    /// The job that has the line, in the CV or waiting for its value, while the duties go in another one: a line is in
    /// one job, and its row says which. It has its years only where another job has the same role and company. Nil for
    /// any other line.
    public func otherJob(of row: ReadyLineRow) -> EntrySummary? {
        guard row.standing != .offered, case .job(let holder) = row.place, holder != job else { return nil }
        let summaries = editor.form.experiences.map { (id: $0.id, summary: $0.summary) }
        guard let summary = summaries.first(where: { $0.id == holder })?.summary else { return nil }
        let isTold = summaries.count { $0.summary.title == summary.title } == 1
        return EntrySummary(title: summary.title, years: isTold ? nil : summary.years)
    }

    public var occasion: ReadyLinesOccasion {
        ReadyLinesOccasion(isOpen: editor.shownCV != nil, job: job, language: editor.held?.language?.tag)
    }

    // MARK: - What the person does

    /// Opens the page, from the card or the menu.
    public func open() { editor.openReadyLines() }

    /// Goes back to the form with a new job, where the duties will go.
    public func addJob() {
        editor.closeReadyLines()
        editor.addRow(to: .experiences)
    }

    /// Opens the page at the first line that waits, where the export's notice leads.
    public func review() {
        open()
        guard let line = rows.first(where: { $0.standing == .waitsForValue }) else { return }
        showAll(line.section)
        lineToShow = line.id
    }

    /// A tap on the line: it goes in the CV, or waits for its value, and a second tap takes it back.
    public func tap(_ id: ReadyLineID) async {
        switch rows.first(where: { $0.id == id })?.standing {
        case .offered: await tick(id)
        case .waitsForValue, .inTheCV: await untick(id)
        case nil: break
        }
    }

    /// Where VoiceOver goes after `undo()` gave back `changed`: the first of these lines that the page shows and that
    /// is on the screen, else the title.
    public func spot(afterUndoing changed: [ReadyLineID], onScreen: Set<ReadyLineID>) -> ReadyLinesSpot {
        let listed = Set(sections.flatMap { $0.curated + $0.open }.map(\.id))
        return changed.first { listed.contains($0) && onScreen.contains($0) }.map(ReadyLinesSpot.line) ?? .title
    }

    /// The catalogue's key of the question on the qualification the law asks for, the coach's own; nil when the page
    /// asks none.
    public var qualificationQuestion: String? {
        guard case .asksQualification(let qualification, _) = status else { return nil }
        return ReadyLinesAnswer.question(on: qualification)
    }

    /// The answer whose question is open again; nil while none is.
    public var reopened: ReadyLinesAnswer? { answers.first { $0.id == editor.reopenedQualification } }

    /// Whether the page has nothing to show: the bank has no line for the trade any more, the CV holds none, and there
    /// is no answer to change.
    public var showsNothing: Bool { hasNoLines && answers.isEmpty }

    /// Whether there is no line to show: none for the trade, or for a person who lacks its qualification.
    public var hasNoLines: Bool {
        switch status {
        case .loading, .asksQualification: false
        case .none, .lines: sections.isEmpty
        }
    }

    /// Whether every value the line waits for is written, so that it can go in the CV.
    public func canPutIn(_ id: ReadyLineID) -> Bool {
        guard let row = rows.first(where: { $0.id == id }), row.hasGap else { return false }
        return row.fields.allSatisfy { $0.takes(typed($0.id, of: id)) }
    }

    private static func shown(_ text: String) -> String? {
        let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return words.isEmpty ? nil : words
    }
}

extension ReadyLineRow {
    var section: ReadyLinesSection.Kind {
        switch place {
        case .summary: .summary
        case .job: .experience
        case .skills: .skills
        }
    }
}
