import Foundation
import PrestoCVApplication
import PrestoCVCoreTestSupport
import PrestoCVDomain
import PrestoCVIntegration
import PrestoCVWorkflowPorts
import Synchronization
import Testing

/// The coach's records in memory.
final class CoachRecordsInMemory: CoachRecordStore {
    let kept = Mutex<[CVID: CoachRecord]>([:])
    let fails = Mutex(false)
    /// Runs once a record is saved.
    let afterSave = Mutex<(@Sendable () async -> Void)?>(nil)
    /// Asked at each save whether the session is still kept, and what it said.
    let sessionWhenSaved = Mutex<(@Sendable () -> Bool)?>(nil)
    let wasKeptWhenSaved = Mutex<Bool?>(nil)

    func record(of cv: CVID) async -> CoachRecord? { kept.withLock { $0[cv] } }
    func save(_ record: CoachRecord) async throws(CoachRecordFailure) {
        if fails.withLock({ $0 }) { throw CoachRecordFailure() }
        let isKept = sessionWhenSaved.withLock { $0 }?()
        wasKeptWhenSaved.withLock { $0 = isKept }
        kept.withLock { $0[record.cv] = record }
        await afterSave.withLock { $0 }?()
    }
    func change(recordOf cv: CVID, _ change: @Sendable (inout CoachRecord) -> Void) async throws(CoachRecordFailure) {
        if fails.withLock({ $0 }) { throw CoachRecordFailure() }
        kept.withLock { kept in
            guard var record = kept[cv] else { return }
            change(&record)
            kept[cv] = record
        }
    }
    func removeRecord(of cv: CVID) async throws(CoachRecordFailure) { kept.withLock { $0[cv] = nil } }
    func recorded() async -> [CVID] { kept.withLock { Array($0.keys) } }
}

/// A record goes with its CV, and with nothing else (#720).
@Suite("The CVs with the coach's records beside them")
struct RecordedCVsTests {
    private let repository = InMemoryCVRepository()
    private let records = CoachRecordsInMemory()
    private var cvs: RecordedCVs { RecordedCVs(repository, maintenance: repository, records: records) }

    private func keepRecord(of id: CVID) async throws {
        try await records.save(CoachRecord(
            cv: id, market: .italy, trade: "nurse", gender: nil, years: nil, qualifications: [:]))
    }

    private func recorded() -> Set<CVID> { records.kept.withLock { Set($0.keys) } }

    /// A CV in the store with its record.
    private func stored() async throws -> CV {
        let cv = try await cvs.create(FixtureCV.full(id: CVID(UUID())))
        try await keepRecord(of: cv.id)
        return cv
    }

    @Test("deleting a CV removes its record alone; a deletion the store refuses leaves it")
    func deletes() async throws {
        let (cv, other) = (try await stored(), try await stored())
        await #expect(throws: RepositoryError.self) { try await cvs.delete(cv.id, revision: cv.revision + 1) }
        #expect(recorded() == [cv.id, other.id])
        try await cvs.delete(cv.id, revision: cv.revision)
        #expect(recorded() == [other.id])
    }

    // MARK: Copies

    private var editing: EditCVWorkflow {
        EditCVWorkflow(repository: cvs, ids: SequentialIDGenerator(), records: cvs)
    }

    private static let profile = ProfileRecord(
        qualities: [.init(label: "Pazienza", token: nil)], aboutThem: "Lavoro bene.",
        choice: ProfileChoice(declined: ["Pazienza."], used: nil))

    @Test("a copy has the answers kept beside the CV, and each goes on with its own")
    func copies() async throws {
        let cv = try await stored()
        var record = CoachRecord(
            cv: cv.id, market: .italy, trade: "nurse", gender: .feminine, years: 6,
            qualifications: ["nursing-degree": false], profile: Self.profile)
        try await records.save(record)
        let copy = try await editing.duplicate(cv, title: "Copia")
        #expect(await records.record(of: copy.id) == CoachRecord(
            cv: copy.id, market: .italy, trade: "nurse", gender: .feminine, years: 6,
            qualifications: ["nursing-degree": false], profile: Self.profile))
        record.qualifications = ["nursing-degree": true]
        try await records.save(record)
        #expect(await records.record(of: copy.id)?.qualifications == ["nursing-degree": false])
    }

    @Test("a copy of a CV with nothing beside it has nothing either")
    func copiesNothing() async throws {
        let cv = try await cvs.create(FixtureCV.full(id: CVID(UUID())))
        _ = try await editing.duplicate(cv, title: "Copia")
        #expect(recorded().isEmpty)
    }

    @Test("the text of a CV deleted elsewhere, stored as a copy, still has the answers")
    func copyOfADeletedCV() async throws {
        let cvs = cvs, cv = try await cvs.create(FixtureCV.full(id: CVID(UUID())))
        try await keepRecord(of: cv.id)
        try await cvs.delete(cv.id, revision: cv.revision)
        #expect(recorded().isEmpty)
        let editing = EditCVWorkflow(repository: cvs, ids: SequentialIDGenerator(), records: cvs)
        let copy = try await editing.duplicate(cv, title: "Copia")
        #expect(recorded() == [copy.id])
    }

    @Test("no copy is made when the answers cannot be kept for it")
    func recordOfACopyFails() async throws {
        let cv = try await stored()
        records.fails.withLock { $0 = true }
        await #expect(throws: EditFailure.unavailable) { _ = try await editing.duplicate(cv, title: "Copia") }
        #expect(try await cvs.list().cvs.map(\.id) == [cv.id])
    }

    @Test("a copy the store refuses leaves no answers behind")
    func copyFails() async throws {
        let cv = CV(id: CVID(UUID()), title: "")
        try await keepRecord(of: cv.id)
        await #expect(throws: EditFailure.notEnoughContent) { _ = try await editing.duplicate(cv, title: "") }
        #expect(recorded() == [cv.id])
    }

    @Test("the launch removes the record of a CV that is gone, and keeps one whose CV is there or can be restored")
    func orphans() async throws {
        let cv = try await stored()
        let (gone, aside) = (CVID(UUID()), CVID(UUID()))
        for id in [gone, aside] { try await keepRecord(of: id) }
        _ = await repository.plantQuarantined(aside, cv: nil, enteredAt: Date(timeIntervalSince1970: 1_797_000_000))
        await cvs.removeOrphanedRecords()
        #expect(recorded() == [cv.id, aside])
    }

    @Test("the launch leaves a damaged file for the first screen's listing to report")
    func leavesTheReport() async throws {
        let damaged = CVID(UUID())
        await repository.plantCorrupt(damaged)
        try await keepRecord(of: try await stored().id)
        await cvs.removeOrphanedRecords()
        #expect(try await cvs.list().issues.count == 1)
    }

    @Test("a store that does not answer leaves every record",
          arguments: [RepositoryError.storeUnavailable(.cannotList), .unreadable(file: "a"), .corrupt(file: "a")])
    func failures(error: RepositoryError) async throws {
        try await keepRecord(of: CVID(UUID()))
        let failing = RecordedCVs(Failing(error: error), maintenance: repository, records: records)
        await failing.removeOrphanedRecords()
        #expect(recorded().count == 1)
    }

    @Test("a quarantine that cannot be read leaves every record")
    func quarantineFails() async throws {
        try await keepRecord(of: CVID(UUID()))
        let unreadable = Failing(error: .unreadable(file: "a"))
        await RecordedCVs(repository, maintenance: unreadable, records: records).removeOrphanedRecords()
        #expect(recorded().count == 1)
    }

    /// A store that fails at everything.
    private struct Failing: CVRepository, CVStoreMaintenance {
        let error: RepositoryError
        func create(_ cv: CV) async throws(RepositoryError) -> CV { throw error }
        func update(_ cv: CV) async throws(RepositoryError) -> CV { throw error }
        func load(_ id: CVID) async throws(RepositoryError) -> CV { throw error }
        func list() async throws(RepositoryError) -> CVListing { throw error }
        func delete(_ id: CVID, revision: Int) async throws(RepositoryError) { throw error }
        func quarantined() async throws(RepositoryError) -> [QuarantinedFile] { throw error }
        func restore(quarantined name: String) async throws(RepositoryError) -> CV { throw error }
        func erase(_ id: CVID) async throws(RepositoryError) { throw error }
        func purgeQuarantine(olderThan date: Date) async throws(RepositoryError) -> Int { throw error }
        func eraseAll(keepingLedger: Bool) async throws(RepositoryError) -> EraseAllReport { throw error }
    }
}
