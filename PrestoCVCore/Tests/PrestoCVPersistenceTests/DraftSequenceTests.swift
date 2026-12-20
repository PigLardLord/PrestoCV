import Testing
import Foundation
import PrestoCVDomain
import PrestoCVApplication
import PrestoCVPersistence

// MARK: Random sequences of the coach's operations and the person's edits

/// A fixed sequence of numbers from a seed, the same on every machine (SplitMix64).
private struct Seeded: RandomNumberGenerator {
    private var state: UInt64

    init(_ seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func pick<T>(_ values: [T]) -> T { values[Int.random(in: values.indices, using: &self)] }

    mutating func chance(_ percent: Int) -> Bool { Int.random(in: 0..<100, using: &self) < percent }
}

private let form = FormHash(String(repeating: "0123456789abcdef", count: 4))!
private let years = LineSlot.counted("years", one: "anno", other: "anni")
private let employer = LineSlot.plain("employer")

/// The lines the coach proposes: plain duties and skills, lines the CV already holds word for word ("Cuoca.",
/// "Primi piatti.", "HACCP"), lines two proposals share, and lines with a gap of either kind or an answer.
private let shapes: [[ProposalPiece]] = [
    [.text("Preparazione dei pasti.")], [.text("Gestione delle scorte")], [.text("Primi piatti.")], [.text("Cuoca.")],
    [.text("HACCP")], [.text("Capo partita da "), .gap(years), .text(".")],
    [.text("Cucina per "), .gap(employer), .text(".")],
    [.text("Lavoro in cucina da "), .answer(years, "10"), .text(".")],
]

/// Ada's CV with a summary, two jobs and a skill, and a draft of `random`'s choosing: from three to eight proposals
/// on the summary, either job or the skills, some removed, and at times an import mark on the summary or a description.
private func startingCV(_ random: inout Seeded) throws -> CV {
    let summary = random.pick(["", "Cuoca.", "Cuoca.\nPrimi piatti."])
    var cv = CV(id: id1, personal: PersonalDetails(fullName: "Ada", summary: summary), sections: CVSections(
        experiences: [Experience(role: "Cuoca", company: "Trattoria", description: "Primi piatti."),
                      Experience(role: "Aiuto cuoca", company: "Mensa")],
        skills: [Skill(name: "HACCP")]))
    let jobs = cv.sections.experiences.compactMap(\.id)
    let places: [ProposalPlace] = [.summary, .skills] + jobs.map(ProposalPlace.experience)
    let proposals = try (0..<Int.random(in: 3...8, using: &random)).map { index in
        let line = try #require(LineID("p\(index)").flatMap { TradeLine(id: $0, source: "model") })
        return try #require(LineProposal(
            line: line, form: form, place: random.pick(places), pieces: random.pick(shapes),
            label: random.pick([.fromAnswers, .typicalOfTheTrade]), state: random.chance(20) ? .removed : .open))
    }
    var marks: [ValuePlace: ValueOrigin] = [:]
    if random.chance(30) { marks[.personal(.summary)] = .imported }
    if random.chance(30) { marks[.entry(.experienceDescription, jobs[0])] = .imported }
    try cv.setDraft(DraftBlock(origins: marks, notPlaced: [], proposals: proposals))
    return cv
}

/// A line for an operation: most of the time one of `likely` (the lines it acts on), else any line of the draft, a
/// handled one included, or one the draft never had.
private func lineID(_ likely: [LineID], of cv: CV, _ random: inout Seeded) throws -> LineID {
    if !likely.isEmpty, random.chance(80) { return random.pick(likely) }
    let draft = cv.draft
    let any = (draft?.proposals.map(\.line.id) ?? []) + (draft?.records.map(\.line.id) ?? []) + (draft?.handled ?? [])
    return random.pick(any + [try #require(LineID("x9"))])
}

/// `text` with its last line equal to `line` changed by `change`; nil removes the line.
private func changingLast(_ line: String, in text: String, to change: String?) -> String {
    var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    guard let index = lines.lastIndex(of: line) else { return text }
    if let change { lines[index] = change } else { lines.remove(at: index) }
    return lines.joined(separator: "\n")
}

/// The person changes the content at `place`: `edit` takes the text there and gives the new one, and `skills` changes
/// the list of skills. A job the CV no longer has is left as it is. The edit reaches the CV through its setters, or as
/// the editor stores its copy, through `holding(contentOf:)`.
private func edit(_ cv: inout CV, at place: ProposalPlace, _ random: inout Seeded, _ edit: (String) -> String,
                  skills: (inout [Skill]) -> Void) {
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

/// One step chosen by `random`, taken on `cv`: an operation of the coach's lines, on a line of the draft or on one it
/// never had, or an edit of the person that touches a confirmed line, a job or a line the coach proposes. Returns what
/// it did, for the message of a failure. An operation that is refused must leave the CV as it was.
private func step(_ cv: inout CV, _ random: inout Seeded) throws -> String {
    let waiting = cv.draft?.proposals.map(\.line.id) ?? [], records = cv.draft?.records ?? []
    let before = cv
    func refusable(_ name: String, _ line: LineID, _ operation: (inout CV) throws(ProposalError) -> Void) -> String {
        do throws(ProposalError) {
            try operation(&cv)
            return "\(name) \(line.value)"
        } catch {
            #expect(cv == before, "\(name) \(line.value) was refused with \(error) and changed the CV")
            return "\(name) \(line.value) refused: \(error)"
        }
    }
    var kind = Int.random(in: 0..<12, using: &random)
    if kind == 7 || kind == 8, records.isEmpty { kind = 0 }                 // no confirmed line to edit: confirm one
    if kind == 9, cv.sections.experiences.isEmpty { kind = 10 }             // no job to delete: add a line
    switch kind {
    case 0, 1, 2:
        let line = try lineID(waiting, of: cv, &random)
        return refusable("confirm", line) { cv throws(ProposalError) in try cv.confirm(line: line) }
    case 3, 4:
        let line = try lineID(records.map(\.line.id), of: cv, &random)
        return refusable("unconfirm", line) { cv throws(ProposalError) in try cv.unconfirm(line: line) }
    case 5:
        let line = try lineID(waiting, of: cv, &random)
        let slots = (cv.draft?.proposals.first { $0.line.id == line }?.pieces ?? []).compactMap { piece -> String? in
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
        let line = try lineID(waiting, of: cv, &random), removing = random.chance(50)
        return refusable(removing ? "remove" : "restore", line) { cv throws(ProposalError) in
            if removing { try cv.remove(line: line) } else { try cv.restore(line: line) }
        }
    case 7, 8:
        let record = random.pick(records), deleting = random.chance(50)
        edit(&cv, at: record.place, &random,
             { changingLast(record.text, in: $0, to: deleting ? nil : record.text + " Ogni giorno.") },
             skills: { skills in
                 guard let index = skills.lastIndex(where: { $0.name == record.text }) else { return }
                 if deleting { skills.remove(at: index) } else { skills[index].name += " Ogni giorno." }
             })
        return "\(deleting ? "delete" : "edit") the line of \(record.line.id.value)"
    case 9:
        var sections = cv.sections
        let index = Int.random(in: sections.experiences.indices, using: &random)
        sections.experiences.remove(at: index)
        cv.setSections(sections)
        return "delete job \(index)"
    case 10, 11:
        let lines = (cv.draft?.proposals ?? []).compactMap { proposal in proposal.text.map { (proposal.place, $0) } }
            + records.map { ($0.place, $0.text) }
        guard !lines.isEmpty else { return "nothing to add" }
        let (place, text) = random.pick(lines)
        edit(&cv, at: place, &random, { $0.isEmpty ? text : $0 + "\n" + text },
             skills: { $0.append(Skill(name: text)) })
        return "add '\(text)' by hand"
    default:
        return "nothing"
    }
}

@Suite("ADR 0036 · any sequence of the coach's operations and the person's edits saves a draft that reads back")
struct DraftSequenceTests {
    static let sequencesPerBatch = 32, steps = 16

    @Test("random sequences of confirm, unconfirm, fill, remove, restore and edits always save and read back",
          arguments: 0..<8)
    func sequencesReadBack(batch: Int) async throws {
        for index in 0..<Self.sequencesPerBatch {
            let seed = UInt64(batch * Self.sequencesPerBatch + index)
            try await run(seed: seed)
        }
    }

    /// One sequence: each step is followed by a save through the save rule and the store, and a load, which must give
    /// the same CV with a draft the reader's check takes. The first failure ends the sequence, with its seed and steps.
    private func run(seed: UInt64) async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        var random = Seeded(seed)
        var cv = try startingCV(&random)
        var done: [String] = []
        for _ in 0..<Self.steps {
            done.append(try step(&cv, &random))
            let what = "seed \(seed): \(done.joined(separator: ", "))"
            #expect(cv.saveCheck() == .ok, "\(what)")
            let saved: CV
            do { saved = try await SaveCV(repository: repo(dir))(cv) } catch {
                Issue.record("\(what): the save failed with \(error)")
                return
            }
            let loaded = try await repo(dir).load(cv.id)
            #expect(loaded == saved, "\(what): the CV read back is another")
            var checked = loaded
            #expect(throws: Never.self, "\(what): the draft read back fails the reader's check") {
                try checked.setDraft(loaded.draft ?? DraftBlock(origins: [:], notPlaced: []))
            }
            cv = saved
        }
    }
}
