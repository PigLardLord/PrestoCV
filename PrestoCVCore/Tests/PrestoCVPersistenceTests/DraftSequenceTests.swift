import Testing
import Foundation
import PrestoCVDomain
import PrestoCVApplication
import PrestoCVPersistence
import PrestoCVCoreTestSupport

// MARK: Random sequences of the coach's operations and the person's edits, from a CV with a draft of its own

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
private func startingCV(_ random: inout SeededRandom) throws -> CV {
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
        var random = SeededRandom(seed)
        var cv = try startingCV(&random)
        var done: [String] = []
        for _ in 0..<Self.steps {
            let step = DraftSteps.step(&cv, &random)
            done.append(step.done)
            let what = "seed \(seed): \(done.joined(separator: ", "))"
            #expect(!step.refusalChangedTheCV, "\(what): the refused operation changed the CV")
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
