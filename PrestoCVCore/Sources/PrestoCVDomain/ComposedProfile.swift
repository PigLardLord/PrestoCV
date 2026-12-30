/// The profile that code composes for a person (#993): the lines they ticked, their years, the qualities they chose
/// and what they wrote, joined in that order as one paragraph. Every word is of a line, an answer, the CV's own text or
/// a fixed text the app gives (`ProfileTexts`). It is a proposal: only `CV.use(_:)` puts it in the CV.

// MARK: - What it is made from

/// What the person told the coach that a profile can say.
public struct ProfileAnswers: Hashable, Sendable {
    /// A quality the person chose, or wrote.
    public struct Quality: Hashable, Sendable {
        /// The words the coach wrote among the skills.
        public let label: String
        /// The option chosen; nil for the person's own words.
        public let token: String?

        public init(label: String, token: String?) { self.label = label; self.token = token }
    }

    /// The years in the trade; nil when not given.
    public let years: Int?
    /// The token of the slot that holds the years in a line.
    public let yearsSlot: String
    public let qualities: [Quality]
    /// The answer to the question on how they describe themselves, which the coach wrote as the CV's profile.
    public let aboutThem: String?

    public init(years: Int?, yearsSlot: String, qualities: [Quality], aboutThem: String?) {
        self.years = years; self.yearsSlot = yearsSlot; self.qualities = qualities; self.aboutThem = aboutThem
    }
}

/// The app's fixed texts of a composed profile in one language.
public struct ProfileTexts: Hashable, Sendable {
    /// What stands for the number in the sentences on the years.
    public static let yearsPlaceholder = "{years}"

    /// The sentence for one year, and for any other number.
    public let oneYear: String, years: String
    /// The words that say years in a text, in lower case: a profile that has one says the years already.
    public let yearWords: Set<String>
    /// The words that make a number of years an age, in lower case: before the number ("I am 45"), and after the word
    /// for years ("years old"). An age does not say the years in the trade.
    public let ageBefore: Set<String>, ageAfter: Set<String>
    /// Each quality by its token, as a part of a list that agrees with nobody's gender.
    public let qualities: [String: String]
    /// The word before the last item of a list.
    public let and: String
    /// The words after which a sentence goes on over a line break, in lower case, where a noun in capitals follows
    /// them ("Ich suche eine / Stelle"). They say nothing on whether a text is cut off: a sentence can end with one.
    public let goesOnAfter: Set<String>

    public init(oneYear: String, years: String, yearWords: Set<String>, ageBefore: Set<String>, ageAfter: Set<String>,
                qualities: [String: String], and: String, goesOnAfter: Set<String> = []) {
        self.oneYear = oneYear; self.years = years; self.yearWords = yearWords
        self.ageBefore = ageBefore; self.ageAfter = ageAfter; self.qualities = qualities; self.and = and
        self.goesOnAfter = goesOnAfter
    }
}

// MARK: - The proposal

public struct ProfileSentence: Hashable, Sendable {
    public enum Source: Hashable, Sendable {
        /// A ready line the person ticked.
        case line(LineID)
        /// The answer on the years, in a fixed text.
        case years
        /// The qualities chosen in fixed texts, or written by the person.
        case qualities
        /// The answer on how they describe themselves, as they wrote it.
        case answer
        /// Another text the CV's profile has now.
        case text
    }

    public let text: String
    public let source: Source
}

/// A profile composed from what a CV has now.
public struct ComposedProfile: Hashable, Sendable {
    public let sentences: [ProfileSentence]
    /// The texts of the profile that seem cut off, which are not in `text`: they leave the CV when it is used.
    public let leftOut: [String]
    /// The profile of the CV it was composed from, the only one it takes the place of.
    public let replaced: String

    public var text: String { sentences.map(\.text).joined(separator: " ") }
}

/// What takes a used profile back.
public struct ProfileChange: Hashable, Sendable {
    let before: String
    let after: String
    let origin: ValueOrigin?
    /// The lines ticked in the profile as they were before, each with its place among the records.
    let records: [IndexedRecord]
    /// The decisions on the texts it took the place of, each with its place among the decisions.
    let decisions: [IndexedDecision]

    struct IndexedRecord: Hashable, Sendable {
        let index: Int
        let record: ConfirmedLine
    }

    struct IndexedDecision: Hashable, Sendable {
        let index: Int
        let decision: TextDecision
    }

    /// Whether the profile of `cv` is still the one this change wrote.
    public func isHeld(by cv: CV) -> Bool { cv.personal.summary == after }
}

extension CV {
    /// The profile composed from the text this CV has now and what the person told the coach; nil when there is nothing
    /// to join, when the CV's profile is a composed one, or when a CV could not hold the result.
    ///
    /// - The texts are those of the profile as they are now, so an edit or a correction is followed: a ticked line as
    ///   it is, and the person's own sentences, with no mark of a list and whole when a line break splits them
    ///   (`TextLines.sentences`). One written twice is said once.
    /// - A quality counts while the CV has it among the skills.
    /// - The years are said only when no sentence of the profile says them, and never as zero.
    /// - Parameters:
    ///   - texts: The fixed texts in the CV's language; nil when the app has none, and then none is used.
    ///   - isCutOff: Whether a text seems cut off: it is then left out, unless the person said that it ends there.
    public func composedProfile(from answers: ProfileAnswers, texts: ProfileTexts?,
                                isCutOff: (String) -> Bool) -> ComposedProfile? {
        guard draft?.origins[.personal(.summary)] != .composed else { return nil }
        func seemsCutOff(_ text: String) -> Bool { isCutOff(text) && !isEndMeant(ofSummaryText: text) }
        let ticked = (draft?.records ?? []).filter { $0.place == .summary }
        func goesOn(_ text: String) -> Bool { seemsCutOff(text) || texts?.goesOn(after: text) ?? false }
        let answered = Set(TextLines.sentences(
            in: TextLines.lines(of: TextRules.multiLine(answers.aboutThem ?? "")), goesOn: goesOn))
        let present = presentTexts(ticked: ticked, goesOn: goesOn)
        var seen: Set<String> = []
        var lines: [ProfileSentence] = [], own: [ProfileSentence] = [], leftOut: [String] = []
        for (text, line) in present {
            let sentence = TextLines.ended(text)
            if seemsCutOff(text) {
                leftOut.append(text)
            } else if !seen.insert(sentence).inserted {
                continue
            } else if let line, !present.contains(where: { $0.line == nil && TextLines.ended($0.text) == sentence }) {
                lines.append(ProfileSentence(text: sentence, source: .line(line)))
            } else {
                own.append(ProfileSentence(text: sentence, source: answered.contains(text) ? .answer : .text))
            }
        }
        let said = (lines + own).map(\.text)
        let saysYears = said.contains { text in
            texts?.sayYears(in: text) ?? false || ticked.contains {
                $0.proposal.answers(answers.yearsSlot) && TextLines.sentence($0.text, in: text) != nil
            }
        }
        let years = saysYears ? nil : texts?.sentence(forYears: answers.years)
        let qualities = Self.sentences(on: answers.qualities.filter { quality in
            sections.skills.contains { $0.name == quality.label }
        }, texts: texts, notIn: said)
        let sentences = lines + [years].compactMap { $0 } + qualities + own
        let profile = ComposedProfile(sentences: sentences, leftOut: leftOut, replaced: personal.summary)
        guard sentences.count > 1 || years != nil || !qualities.isEmpty, CVLimits.fits(profile.text) else { return nil }
        return profile
    }

    /// The texts of the profile in their order: each of the `ticked` lines with its id, and between them the person's
    /// own sentences.
    private func presentTexts(ticked: [ConfirmedLine],
                              goesOn: (String) -> Bool) -> [(text: String, line: LineID?)] {
        var texts: [(text: String, line: LineID?)] = [], own: [String] = []
        func takeOwn() {
            texts += TextLines.sentences(in: own, goesOn: goesOn).map { ($0, nil) }
            own = []
        }
        for line in TextLines.lines(of: personal.summary) {
            let text = LineID.trimmedLine(line)
            if let record = ticked.first(where: { LineID.trimmedLine($0.text) == text }) {
                takeOwn()
                texts.append((text, record.line.id))
            } else {
                own.append(line)
            }
        }
        takeOwn()
        return texts
    }

    /// The qualities the sentences of the profile do not say yet: those with a fixed text as one list, then the
    /// person's own words as another, each said once. In a list only the last one keeps its full stop.
    private static func sentences(on qualities: [ProfileAnswers.Quality], texts: ProfileTexts?,
                                  notIn said: [String]) -> [ProfileSentence] {
        var known = said
        func isNew(_ words: String) -> Bool {
            guard !words.isEmpty, !known.contains(where: { TextLines.says(words, in: $0) }) else { return false }
            known.append(words)
            return true
        }
        let fixed = qualities.compactMap { $0.token.flatMap { texts?.qualities[$0] } }.filter(isNew)
        // A number at the start of one label is the person's own: there is no list of numbers
        let written = qualities.filter { $0.token == nil }.map(\.label)
            .map { TextLines.listNumber(of: $0) == nil ? TextLines.withoutListMark($0) : $0 }
            .filter { isNew(TextLines.withoutStop($0)) }
        let list = (written.dropLast().map(TextLines.withoutStop) + written.suffix(1)).joined(separator: ", ")
        return [texts.map { $0.list(fixed) } ?? "", list].filter { !$0.isEmpty }.map { list in
            ProfileSentence(text: TextLines.ended(list.prefix(1).uppercased() + list.dropFirst()), source: .qualities)
        }
    }

    // MARK: Using it

    /// Puts `profile` in the place of the text it was composed from, with its own origin (`ValueOrigin.composed`). Its
    /// ticked lines stay ticked, each as a sentence of it: the person can take one out as anywhere else (`unconfirm`).
    /// - Returns: What takes it back, or nil when the CV has another profile now: it is left as it is.
    @discardableResult
    public mutating func use(_ profile: ComposedProfile) -> ProfileChange? {
        guard personal.summary == profile.replaced else { return nil }
        let ticked = draft?.records ?? []
        let lines = profile.sentences.compactMap { if case .line(let id) = $0.source { id } else { nil } }
        let change = profileChange(to: profile.text)
        writeProfile(profile.text, origin: .composed)
        // A line of its own that was not taken as the line's sentence is the person's: they wrote the same words
        keepTicked(ticked.filter { record in
            draft?.records.contains(record) == true || lines.contains(record.line.id)
        })
        return change
    }

    /// Puts in the person's own `words`, which they wrote over `profile`. Words that are not the profile's are theirs,
    /// with no origin; a ticked line they left as it is stays ticked. When it is refused the CV is left as it is.
    @discardableResult
    public mutating func use(
        _ profile: ComposedProfile, as words: String
    ) throws(TextAnswerError) -> ProfileChange {
        let written = TextRules.multiLine(words).drop(while: \.isWhitespace)
        let words = String(written.reversed().drop(while: \.isWhitespace).reversed())
        guard !words.isEmpty else { throw .emptyText }
        guard CVLimits.fits(words) else { throw .noRoom }
        var changed = self
        guard let change = changed.use(profile) else { throw .textChanged }
        var details = changed.personal
        details.summary = words
        changed.setPersonalDetails(details)
        guard changed.saveCheck() == .ok || saveCheck() != .ok else { throw .noRoom }
        self = changed
        return ProfileChange(before: change.before, after: words, origin: change.origin, records: change.records,
                             decisions: change.decisions)
    }

    /// Takes back a profile used in an earlier opening of the CV, of which only the two texts are kept: `before` is the
    /// profile again, as the person's own text. A ticked line that both texts have stays ticked. When it is refused,
    /// since the CV has not `used` any more or could not hold `before`, the CV is left as it is.
    /// - Returns: What brings `used` back.
    @discardableResult
    public mutating func takeBack(_ used: String, to before: String) throws(TextAnswerError) -> ProfileChange {
        guard personal.summary == used else { throw .textChanged }
        guard CVLimits.fits(before) else { throw .noRoom }
        var changed = self
        let ticked = draft?.records ?? [], change = profileChange(to: before)
        changed.writeProfile(before, origin: nil)
        changed.keepTicked(ticked)
        guard changed.saveCheck() == .ok || saveCheck() != .ok else { throw .noRoom }
        self = changed
        return change
    }

    /// Takes a used profile back: the text that was there, with its lines ticked as they were.
    /// - Returns: Whether it did; not when the profile changed since, and then the CV is left as it is.
    public mutating func undo(_ change: ProfileChange) -> Bool {
        guard change.isHeld(by: self) else { return false }
        writeProfile(change.before, origin: change.origin)
        for kept in change.records { settle(kept.record.line.id, handled: false) }
        guard !change.records.isEmpty || !change.decisions.isEmpty else { return true }
        let block = draft ?? DraftBlock(origins: [:], notPlaced: [])
        var records = block.records, decisions = block.decisions
        for kept in change.records { records.insert(kept.record, at: min(kept.index, records.count)) }
        for kept in change.decisions { decisions.insert(kept.decision, at: min(kept.index, decisions.count)) }
        draft = block.changing(proposals: block.proposals, records: records).changing(decisions: decisions)
        return true
    }

    /// What takes back a change of the profile to `after`, made from this CV.
    private func profileChange(to after: String) -> ProfileChange {
        ProfileChange(before: personal.summary, after: after, origin: draft?.origins[.personal(.summary)],
                      records: (draft?.records ?? []).enumerated().filter { $0.element.place == .summary }
                          .map { .init(index: $0.offset, record: $0.element) },
                      decisions: (draft?.decisions ?? []).enumerated()
                          .filter { $0.element.place == .personal(.summary) }
                          .map { .init(index: $0.offset, decision: $0.element) })
    }

    /// Writes the profile. A composed one is another text than each it joins, so what the person decided on those goes
    /// (`DraftBlock.heldDecisions`).
    private mutating func writeProfile(_ text: String, origin: ValueOrigin?) {
        var details = personal
        details.summary = text
        setPersonalDetails(details)
        guard let origin else { return }
        draft = (draft ?? DraftBlock(origins: [:], notPlaced: [])).marking(.personal(.summary), as: origin)
    }
}

private extension LineProposal {
    /// Whether the line holds an answer in the slot `token`.
    func answers(_ token: String) -> Bool {
        pieces.contains { if case .answer(let slot, _) = $0 { slot.token == token } else { false } }
    }
}

private extension ProfileTexts {
    /// Whether `text` says a number of years that is not an age.
    func sayYears(in text: String) -> Bool {
        let text = text.lowercased()
        let words = text.split { !$0.isLetter && !$0.isNumber }
        return words.indices.contains { index in
            yearWords.contains(String(words[index].drop(while: \.isNumber))) && !isAge(at: index, of: words, in: text)
        }
    }

    /// Whether the word for years at `index` ends an age: a word of `ageAfter` is one of the two after it, or one of
    /// `ageBefore` stands before the number and the clause ends there ("I am 45 years and ...", not "of experience").
    private func isAge(at index: Int, of words: [Substring], in text: String) -> Bool {
        let next = words[(index + 1)...]
        if next.prefix(2).contains(where: { ageAfter.contains(String($0)) }) { return true }
        guard index >= 2, ageBefore.contains(String(words[index - 2])) else { return false }
        guard let word = next.first, text[words[index].endIndex..<word.startIndex].allSatisfy(\.isWhitespace)
        else { return true }
        return String(word) == and
    }

    /// Whether `text` ends with a word after which a sentence goes on.
    func goesOn(after text: String) -> Bool {
        goesOnAfter.contains(String(text.reversed().prefix(while: \.isLetter).reversed()).lowercased())
    }

    func sentence(forYears count: Int?) -> ProfileSentence? {
        guard let count, count > 0 else { return nil }
        let text = (count == 1 ? oneYear : years).replacing(Self.yearsPlaceholder, with: String(count))
        return ProfileSentence(text: text, source: .years)
    }

    func list(_ items: [String]) -> String {
        guard let last = items.last, items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " " + and + " " + last
    }
}
