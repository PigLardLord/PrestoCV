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

/// The card under the person's own in the editor, which opens the page: what it promises.
public enum ReadyLinesCard: Hashable, Sendable {
    /// Phrases to copy and skills to tick, or a qualification to answer on first.
    case phrases
    /// Skills alone: the trade has no phrase written for it.
    case skills
}

/// The skills as the page shows them: a few, until the person asks for all. Those that ask for a qualification the
/// person lacks come first, and all show: the page's warning counts them once in the CV.
public struct ReadyLinesSection: Hashable, Sendable {
    /// The skills that ask for a qualification the person lacks, those written for the bank, and those of the CV the
    /// bank offers no more.
    public let curated: [ReadyLineRow]
    /// The skills of the public databases, under them.
    public let open: [ReadyLineRow]
    /// How many skills the page does not show: never one alone.
    public let more: Int
    public let inTheCV: Int
    /// All the skills, those not shown too.
    public let total: Int

    /// Whether a small heading stands between the two: it says where the skills after it come from.
    public var headsTheOpenLines: Bool { !curated.isEmpty && !open.isEmpty }

    private static let first = 4

    /// - Parameter lacking: The lines that ask for a qualification the person lacks.
    init(_ rows: [ReadyLineRow], lacking: Set<LineID>, showsAll: Bool) {
        // By their ids, so that they stay in one order whatever the CV has
        let toCheck = rows.filter { lacking.contains($0.id.line) }.sorted { $0.id.line.value < $1.id.line.value }
        let others = rows.filter { !lacking.contains($0.id.line) }
        let isOpen = { (row: ReadyLineRow) in row.source?.isCurated == false }
        // A skill taken that is offered no more is listed last: with the curated ones it would hide behind the open
        // ones
        let sorted = others.filter { !isOpen($0) } + others.filter(isOpen)
        let shown = showsAll ? sorted[...] : sorted.firstShown(max(0, Self.first - toCheck.count))
        curated = toCheck + shown.filter { !isOpen($0) }
        open = shown.filter(isOpen)
        more = others.count - shown.count
        inTheCV = rows.count { $0.standing == .inTheCV }
        total = rows.count
    }
}

extension Array {
    /// The first `count`, or all when only one more is left: it takes the room of the button that would show it.
    func firstShown(_ count: Int) -> ArraySlice<Element> {
        self.count <= count + 1 ? self[...] : prefix(count)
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

/// When the lines are read again: the CV opened, or has another language.
public struct ReadyLinesOccasion: Hashable, Sendable {
    let isOpen: Bool
    let language: String?
}

extension ReadyLineRow {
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
        switch status {
        case .loading, .none: nil
        case .asksQualification: .phrases
        case .lines(let heading):
            if heading.isInAnotherLanguage { nil } else if !examples.isEmpty { .phrases } else {
                rows.isEmpty ? nil : .skills
            }
        }
    }

    /// The lines that wait for a value, at the top of the page: those a CV has from when the phrases were ticked, and
    /// any skill with a value to write.
    public var toComplete: [ReadyLineRow] { rows.filter { $0.standing == .waitsForValue } }

    /// The skills to tick and those in the CV; nil while there is none.
    public var skills: ReadyLinesSection? {
        let skills = rows.filter { $0.place == .skills && $0.standing != .waitsForValue }
        return skills.isEmpty ? nil
            : ReadyLinesSection(skills, lacking: linesLackingAQualification, showsAll: showsAllSkills)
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

    public var occasion: ReadyLinesOccasion {
        ReadyLinesOccasion(isOpen: editor.shownCV != nil, language: editor.held?.language?.tag)
    }

    // MARK: - What the person does

    /// Opens the page, from the card or the menu.
    public func open() { editor.openReadyLines() }

    /// Opens the page at the first line that waits, where the export's notice leads.
    public func review() {
        open()
        lineToShow = firstWaiting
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
        let skills = skills.map { $0.curated + $0.open } ?? []
        let listed = Set((toComplete + skills).map(\.id))
        return changed.first { listed.contains($0) && onScreen.contains($0) }.map(ReadyLinesSpot.line) ?? .title
    }

    /// Where VoiceOver goes as the line `id`, one of those to complete, goes from there, in the CV or let go: to the
    /// next one that waits, else to the title.
    public func spot(afterCompleting id: ReadyLineID) -> ReadyLinesSpot {
        toComplete.first { $0.id != id }.map { .line($0.id) } ?? .title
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
        case .none, .lines: rows.isEmpty && examples.isEmpty
        }
    }

    /// Whether every value the line waits for is written, so that it can go in the CV.
    public func canPutIn(_ id: ReadyLineID) -> Bool {
        guard let row = rows.first(where: { $0.id == id }), row.hasGap else { return false }
        return row.fields.allSatisfy { $0.takes(typed($0.id, of: id)) }
    }
}
