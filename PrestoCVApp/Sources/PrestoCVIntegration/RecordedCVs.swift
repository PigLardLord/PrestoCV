import PrestoCVApplication
import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The CV store with the coach's records beside it (#720): a record goes with its CV. Deleting a CV cannot be undone, so
/// its record is removed as soon as the store has deleted it, and stays when the deletion fails.
public struct RecordedCVs: CVRepository {
    private let store: any CVRepository
    private let maintenance: any CVStoreMaintenance
    private let records: any CoachRecordStore

    /// - Parameter maintenance: what `store` set aside, which can still be restored.
    public init(_ store: any CVRepository, maintenance: any CVStoreMaintenance, records: any CoachRecordStore) {
        self.store = store
        self.maintenance = maintenance
        self.records = records
    }

    @concurrent public func create(_ cv: CV) async throws(RepositoryError) -> CV { try await store.create(cv) }
    @concurrent public func update(_ cv: CV) async throws(RepositoryError) -> CV { try await store.update(cv) }
    @concurrent public func load(_ id: CVID) async throws(RepositoryError) -> CV { try await store.load(id) }
    @concurrent public func list() async throws(RepositoryError) -> CVListing { try await store.list() }

    @concurrent public func delete(_ id: CVID, revision: Int) async throws(RepositoryError) {
        try await store.delete(id, revision: revision)
        await remove(id)
    }

    /// Removes the records whose CV is gone, for the launch: one the app was closed before removing, or whose CV was
    /// erased another way. A record goes only when the store answers that the CV is not there and holds no copy of it
    /// set aside; after any failure it stays. It asks for each CV and never lists them: the store reports a damaged file
    /// once, on the listing that sets it aside, and that listing is the first screen's.
    @concurrent public func removeOrphanedRecords() async {
        var gone: [CVID] = []
        for id in await records.recorded() {
            do {
                _ = try await store.load(id)
            } catch .notFound {
                gone.append(id)
            } catch {
                continue
            }
        }
        guard !gone.isEmpty else { return }
        let restorable: Set<CVID>
        do { restorable = Set(try await maintenance.quarantined().map(\.id)) } catch { return }
        for id in gone where !restorable.contains(id) { await remove(id) }
    }

    /// A record that stays is found again at the next launch, and the store logged why, so nothing is told.
    @concurrent private func remove(_ id: CVID) async {
        do { try await records.removeRecord(of: id) } catch { return }
    }
}
