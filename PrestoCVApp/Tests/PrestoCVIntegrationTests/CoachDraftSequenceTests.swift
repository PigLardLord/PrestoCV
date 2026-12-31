import DiagnosticLogging
import Foundation
import PrestoCVApplication
import PrestoCVCoreTestSupport
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVPersistence
import Testing

/// The store of a test, in a folder of its own, without file protection (a locked keybag refuses a protected write).
private func store(_ folder: URL) -> FileCVRepository {
    FileCVRepository(directory: folder, clock: SteppingClock(), logger: SilentLogger(),
                     quarantine: FileQuarantine(store: folder, clock: SteppingClock()),
                     options: StoreOptions(protection: .unprotected))
}

@Suite("ADR 0036 · the CV the coach makes, then any sequence of the person's steps, saves and reads back (#874)")
struct CoachDraftSequenceTests {
    static let sequencesPerPerson = 24, steps = 16

    @Test("The CV the coach makes saves and reads back equal, with the draft the reader's check takes",
          arguments: try CoachedPerson.everyone())
    func coachedCVReadsBack(person: CoachedPerson) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("coach-cv-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let cv = try CoachResultMapper().cv(from: try person.result(), form: person.form, seed: person.seed)
        let saved = try await SaveCV(repository: store(folder))(cv)
        let loaded = try await store(folder).load(cv.id)
        #expect(loaded == saved)
        #expect(loaded.draft == cv.draft)
        #expect(loaded.personal == cv.personal && loaded.sections == cv.sections,
                "the content read back is the coach's")
    }

    @Test("Random steps from the coach's CV (confirm, unconfirm, fill, remove, restore, edit) save and read back",
          arguments: try CoachedPerson.everyone())
    func sequencesReadBack(person: CoachedPerson) async throws {
        let start = try CoachResultMapper().cv(from: try person.result(), form: person.form, seed: person.seed)
        for index in 0..<Self.sequencesPerPerson {
            try await run(from: start, seed: UInt64(index), person: person.name)
        }
    }

    /// One sequence, the steps of `DraftSteps` from the coach's CV: each step is followed by a save through the save
    /// rule and the store, and a load, which must give the same CV with a draft the reader's check takes. The first
    /// failure ends the sequence, with its seed and steps.
    private func run(from start: CV, seed: UInt64, person: String) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("coach-cv-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        var random = SeededRandom(seed)
        var cv = start
        var done: [String] = []
        for _ in 0..<Self.steps {
            let step = DraftSteps.step(&cv, &random)
            done.append(step.done)
            let what = "\(person), seed \(seed): \(done.joined(separator: ", "))"
            #expect(!step.refusalChangedTheCV, "\(what): the refused operation changed the CV")
            #expect(cv.saveCheck() == .ok, "\(what)")
            let saved: CV
            do { saved = try await SaveCV(repository: store(folder))(cv) } catch {
                Issue.record("\(what): the save failed with \(error)")
                return
            }
            let loaded = try await store(folder).load(cv.id)
            #expect(loaded == saved, "\(what): the CV read back is another")
            var checked = loaded
            #expect(throws: Never.self, "\(what): the draft read back fails the reader's check") {
                try checked.setDraft(loaded.draft ?? DraftBlock(origins: [:], notPlaced: []))
            }
            cv = saved
        }
    }
}
