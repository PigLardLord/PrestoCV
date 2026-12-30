import Foundation
import PrestoCVDomain

// MARK: Random sequences of the coach's operations and the person's edits

/// A fixed sequence of numbers from a seed, the same on every machine (SplitMix64): the random choices of the draft's
/// property tests (`DraftSteps`).
public struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    public init(_ seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// One of `values`, which must not be empty.
    public mutating func pick<T>(_ values: [T]) -> T { values[Int.random(in: values.indices, using: &self)] }

    public mutating func chance(_ percent: Int) -> Bool { Int.random(in: 0..<100, using: &self) < percent }
}

/// What one step did, for the message of a failure, and whether an operation the CV refused changed it, which it must
/// never do.
public struct TakenDraftStep: Sendable {
    public let done: String
    public let refusalChangedTheCV: Bool
}

/// The steps of the draft's property tests (ADR 0036): an operation of the coach's lines, on a line of the draft or on
/// one it never had, or an edit of the person that touches a confirmed line, a job or a line the coach proposes. The
/// persistence tests run them from a CV with a draft of their own; the integration tests from the CV the coach made of
/// a person's answers.
public enum DraftSteps {
    /// One step chosen by `random`, taken on `cv`. An operation that is refused must leave the CV as it was.
    public static func step(_ cv: inout CV, _ random: inout SeededRandom) -> TakenDraftStep {
        let waiting = cv.draft?.proposals.map(\.line.id) ?? [], records = cv.draft?.records ?? []
        let before = cv
        func refusable(_ name: String, _ line: LineID,
                       _ operation: (inout CV) throws(ProposalError) -> Void) -> TakenDraftStep {
            do throws(ProposalError) {
                try operation(&cv)
                return TakenDraftStep(done: "\(name) \(line.value)", refusalChangedTheCV: false)
            } catch {
                return TakenDraftStep(done: "\(name) \(line.value) refused: \(error)",
                                      refusalChangedTheCV: cv != before)
            }
        }
        func did(_ text: String) -> TakenDraftStep { TakenDraftStep(done: text, refusalChangedTheCV: false) }
        var kind = Int.random(in: 0..<21, using: &random)
        if kind == 7 || kind == 8, records.isEmpty { kind = 0 }     // no confirmed line to edit: confirm one
        if kind == 9, cv.sections.experiences.isEmpty { kind = 10 } // no job to delete: add a line
        switch kind {
        case 0, 1, 2:
            let line = lineID(waiting, of: cv, &random)
            return refusable("confirm", line) { cv throws(ProposalError) in try cv.confirm(line: line) }
        case 3, 4:
            let line = lineID(records.map(\.line.id), of: cv, &random)
            return refusable("unconfirm", line) { cv throws(ProposalError) in try cv.unconfirm(line: line) }
        case 5:
            let line = lineID(waiting, of: cv, &random)
            let pieces = cv.draft?.proposals.first { $0.line.id == line }?.pieces ?? []
            let slots = pieces.compactMap { piece -> String? in
                switch piece {
                case .gap(let slot), .answer(let slot, _): slot.token
                case .text: nil
                }
            }
            let token = !slots.isEmpty && random.chance(80) ? random.pick(slots) : random.pick(["years", "employer"])
            let answer = random.pick(["", " ", "1", "4", "Rossi", " 2 "])
            return refusable("fill \(token) with '\(answer)' in", line) { cv throws(ProposalError) in
                try cv.fillGap(token, inLine: line, with: answer)
            }
        case 6:
            let line = lineID(waiting, of: cv, &random), removing = random.chance(50)
            return refusable(removing ? "remove" : "restore", line) { cv throws(ProposalError) in
                if removing { try cv.remove(line: line) } else { try cv.restore(line: line) }
            }
        case 7, 8:
            let record = random.pick(records), deleting = random.chance(50)
            edit(&cv, at: record.place, &random,
                 { changingLast(record.text, in: $0, to: deleting ? nil : record.text + " Ogni giorno.") },
                 skills: { skills in
                     guard let index = skills.lastIndex(where: { $0.name == record.text }) else { return }
                     if deleting {
                         skills.remove(at: index)
                     } else if skills[index].level == nil {
                         skills[index].level = SkillLevel(3)
                     } else {
                         skills[index].name += " Ogni giorno."
                     }
                 })
            return did("\(deleting ? "delete" : "edit") the line of \(record.line.id.value)")
        case 9:
            var sections = cv.sections
            let index = Int.random(in: sections.experiences.indices, using: &random)
            sections.experiences.remove(at: index)
            cv.setSections(sections)
            return did("delete job \(index)")
        case 10, 11:
            let lines = (cv.draft?.proposals ?? []).compactMap { proposal in
                proposal.text.map { (proposal.place, $0) }
            }
                + records.map { ($0.place, $0.text) }
            guard !lines.isEmpty else { return did("nothing to add") }
            let (place, text) = random.pick(lines)
            edit(&cv, at: place, &random, { $0.isEmpty ? text : $0 + "\n" + text },
                 skills: { $0.append(Skill(name: text)) })
            return did("add '\(text)' by hand")
        case 12, 13:
            let line = lineID(waiting + records.map(\.line.id), of: cv, &random), undoing = random.chance(50)
            let words = random.pick(["Parole mie.", "Altre parole.", " ", records.first?.text ?? "Parole mie."])
            return refusable("rewrite\(undoing ? " and undo" : "") as '\(words)'", line) { cv throws(ProposalError) in
                let change = try cv.changeLine(line, offered: nil) { cv throws(ProposalError) in
                    try cv.rewrite(line: line, as: words)
                }
                if undoing, let change { try cv.undo(change) }
            }
        case 14:
            guard let offered = (cv.draft?.proposals ?? []).randomElement(using: &random) else {
                return did("nothing to offer")
            }
            let other = LineID("n\(Int.random(in: 0..<3, using: &random))") ?? offered.line.id
            let id = random.chance(50) ? offered.line.id : other
            guard let line = TradeLine(id: id, source: offered.line.source),
                  let proposal = LineProposal(line: line, form: offered.form, place: offered.place,
                                              pieces: offered.pieces, label: offered.label)
            else { return did("nothing to offer") }
            return refusable("keep the offered", id) { cv throws(ProposalError) in try cv.keep(proposal) }
        case 15:
            let line = lineID(waiting + (cv.draft?.handled ?? []), of: cv, &random)
            return refusable("let go of", line) { cv throws(ProposalError) in try cv.letGo(line: line) }
        case 16:
            return useProfile(&cv, isEdited: random.chance(50), undoing: random.chance(50))
        case 17, 18, 19:
            return answer(&cv, &random)
        case 20:
            guard let text = cv.ownTexts(isCutOff: { _ in false }).filter({ $0.decision != nil })
                .randomElement(using: &random) else { return did("no decided text to edit") }
            let place: ProposalPlace
            switch text.place {
            case .personal: place = .summary
            case .entry(_, let id): place = .experience(id)
            case .interest: return did("no decided text to edit")
            }
            let words = random.chance(50) ? nil : "Riscritto."
            edit(&cv, at: place, &random, { changingLast(text.text, in: $0, to: words) }, skills: { _ in })
            return did("edit the decided '\(text.text)'")
        default:
            return did("nothing")
        }
    }

    /// The person decides on one of their texts, and may take the answer back, which must leave the CV as it was.
    private static func answer(_ cv: inout CV, _ random: inout SeededRandom) -> TakenDraftStep {
        let before = cv
        guard let text = cv.ownTexts(isCutOff: { _ in false }).randomElement(using: &random) else {
            return TakenDraftStep(done: "no text to decide on", refusalChangedTheCV: false)
        }
        let proposal = random.pick(["Corretto.", "Primi piatti.", text.decision?.written ?? "Corretto.", " "])
        let answer = random.pick([
            TextAnswer.use(proposal: proposal), .keep(proposal: proposal), .leaveAsItIs,
            .edit(proposal: proposal, words: random.pick(["Parole mie.", "Cuoca.", text.text, ""])),
            .complete(words: random.pick([text.text + " e altro", "Cuoca.", "due\nrighe", ""])),
        ])
        let undoing = random.chance(50), done = "answer \(answer) to '\(text.text)'"
        do throws(TextAnswerError) {
            let change = try cv.answer(answer, to: text, isCutOff: { _ in false })
            guard undoing, let change else { return TakenDraftStep(done: done, refusalChangedTheCV: false) }
            let undone = cv.undo(change)
            return TakenDraftStep(done: done + " and undo", refusalChangedTheCV: !undone || cv != before)
        } catch {
            return TakenDraftStep(done: "\(done) refused: \(error)", refusalChangedTheCV: cv != before)
        }
    }

    /// The person uses the profile composed from the CV's lines, as it is or in words of theirs, and may take it back,
    /// which must leave the CV as it was. Before that they go back to the text of before by its words alone, as in
    /// another opening of the CV, and take that back, which must leave the CV with the used profile.
    private static func useProfile(_ cv: inout CV, isEdited: Bool, undoing: Bool) -> TakenDraftStep {
        let before = cv
        let answers = ProfileAnswers(years: 5, yearsSlot: "years", qualities: [], aboutThem: nil)
        let texts = ProfileTexts(oneYear: "{years} anno.", years: "{years} anni.", yearWords: ["anno", "anni"],
                                 ageBefore: [], ageAfter: [], qualities: [:], and: "e")
        guard let profile = cv.composedProfile(from: answers, texts: texts, isCutOff: { _ in false }) else {
            return TakenDraftStep(done: "no profile to use", refusalChangedTheCV: cv != before)
        }
        let done = isEdited ? "use the profile in other words" : "use the profile"
        do throws(TextAnswerError) {
            let words = isEdited ? String(profile.text.dropLast()) + " e altro." : profile.text
            let change = try cv.use(profile, as: words)
            guard undoing else { return TakenDraftStep(done: done, refusalChangedTheCV: false) }
            let used = cv
            let back = try cv.takeBack(used.personal.summary, to: before.personal.summary)
            guard cv.personal == before.personal, cv.undo(back), cv == used else {
                return TakenDraftStep(done: done + ", go back and undo", refusalChangedTheCV: true)
            }
            let undone = cv.undo(change)
            return TakenDraftStep(done: done + " and undo", refusalChangedTheCV: !undone || cv != before)
        } catch {
            return TakenDraftStep(done: "\(done) refused: \(error)", refusalChangedTheCV: cv != before)
        }
    }

    /// A line for an operation: most of the time one of `likely` (the lines it acts on), else any line of the draft, a
    /// handled one included, or one the draft never had.
    private static func lineID(_ likely: [LineID], of cv: CV, _ random: inout SeededRandom) -> LineID {
        if !likely.isEmpty, random.chance(80) { return random.pick(likely) }
        let draft = cv.draft
        let any = (draft?.proposals.map(\.line.id) ?? []) + (draft?.records.map(\.line.id) ?? [])
            + (draft?.handled ?? [])
        return random.pick(any + (LineID("x9").map { [$0] } ?? []))
    }

    /// `text` with its last line equal to `line` changed by `change`; nil removes the line.
    private static func changingLast(_ line: String, in text: String, to change: String?) -> String {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let index = lines.lastIndex(of: line) else { return text }
        if let change { lines[index] = change } else { lines.remove(at: index) }
        return lines.joined(separator: "\n")
    }

    /// The person changes the content at `place`: `edit` takes the text there and gives the new one, and `skills`
    /// changes the list of skills. A job the CV no longer has is left as it is. The edit reaches the CV through its
    /// setters, or as the editor stores its copy, through `holding(contentOf:)`.
    private static func edit(_ cv: inout CV, at place: ProposalPlace, _ random: inout SeededRandom,
                             _ edit: (String) -> String, skills: (inout [Skill]) -> Void) {
        var copy = cv
        switch place {
        case .summary:
            var details = copy.personal
            details.summary = edit(details.summary)
            copy.setPersonalDetails(details)
        case .experience(let id):
            var sections = copy.sections
            guard let index = sections.experiences.firstIndex(where: { $0.id == id }) else { return }
            sections.experiences[index].description = edit(sections.experiences[index].description)
            copy.setSections(sections)
        case .skills:
            var sections = copy.sections
            skills(&sections.skills)
            copy.setSections(sections)
        }
        cv = random.chance(50) ? copy : cv.holding(contentOf: copy)
    }
}
