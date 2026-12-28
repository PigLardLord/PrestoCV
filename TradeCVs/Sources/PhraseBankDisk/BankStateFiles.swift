import Foundation
import PhraseBankUpdates

// MARK: - The trust state

/// The adapter of `BankStateStore`: the state's last two copies, `state-a.json` and `state-b.json`, of schema 1
/// (`BankStateFileV1`). A save writes over a damaged copy, or else over the older one, so the newest one that reads is
/// there until another is whole.
///
/// - A copy that is damaged, that cannot be read now or that a newer version of the app wrote is given as `unreadable`,
///   before the others, since it may be the newest. The last two are never written over (R12): while both are such, a
///   save throws.
/// - It judges no signature: the keeper verifies every envelope at each load.
///
/// The composition makes one for the app, and the actor serves its calls one at a time.
public actor BankStateFiles: BankStateStore {
    private static let names = ["state-a.json", "state-b.json"]
    private var folder: BankFolder

    /// - Parameter folder: the bank's own folder, which the bank's stores share. It is made at the first write.
    public init(folder: URL, protection: any BankFolderProtecting) {
        self.folder = BankFolder(folder, protection: protection)
    }

    public func load() async throws -> [StoredBankCopy] {
        var states: [BankStateFileV1] = []
        var unreadable: [StoredBankCopy] = []
        for copy in try copies() {
            switch copy.found {
            case .success(nil): break
            case .success(let state?): states.append(state)
            case .failure: unreadable.append(.unreadable)
            }
        }
        return unreadable + states.sorted { $0.sequence > $1.sequence }.map { .state($0.state) }
    }

    public func save(_ state: StoredBankState) async throws {
        try folder.prepare()
        // The lowest is written over: no copy, then a damaged one, then the older state.
        var place: (url: URL, age: Int)?
        var newest = 0
        var refusal = BankDiskFailure.unreadable
        for copy in try copies() {
            let age: Int
            switch copy.found {
            case .success(nil): age = -2
            case .failure(.damaged): age = -1
            case .success(let state?):
                age = state.sequence
                newest = max(newest, age)
            case .failure(let failure):
                refusal = failure
                continue
            }
            if place.map({ age < $0.age }) ?? true { place = (copy.url, age) }
        }
        guard let place else { throw refusal }
        try BankStateFileV1(state, sequence: newest + 1).write(to: place.url)
    }

    private struct Copy {
        let url: URL
        let found: Result<BankStateFileV1?, BankDiskFailure>
    }

    private func copies() throws(BankDiskFailure) -> [Copy] {
        guard try folder.exists() else { return [] }
        return Self.names.map { name in
            let url = folder.url.appendingPathComponent(name)
            return Copy(url: url, found: Result { () throws(BankDiskFailure) in try BankStateFileV1.read(url) })
        }
    }
}

/// The file of a state, schema 1: the envelopes as they came, in base 64, and `sequence`, one more at each save, which
/// tells the newer copy.
struct BankStateFileV1: StoredFormat {
    static let version = 1
    /// The base 64 of the longest chain and the largest manifest takes 11.1 MiB.
    static let maxBytes = 12 * 1_024 * 1_024
    /// Far more saves than a device makes, and one more never overflows.
    private static let numbers = 1...9_007_199_254_740_991

    let schemaVersion: Int
    let sequence: Int
    let generation: Int
    let rootMessages: [Data]
    let manifest: Data?

    init(_ state: StoredBankState, sequence: Int) {
        schemaVersion = Self.version
        self.sequence = sequence
        generation = state.generation
        rootMessages = state.rootMessages
        manifest = state.manifest
    }

    var state: StoredBankState {
        StoredBankState(generation: generation, rootMessages: rootMessages, manifest: manifest)
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case schemaVersion, sequence, generation, rootMessages, manifest
    }

    init(from decoder: any Decoder) throws {
        let fields = try StrictFields<CodingKeys>(decoder)
        schemaVersion = try fields.value(.schemaVersion, Int.self)
        sequence = try fields.number(.sequence, in: Self.numbers)
        generation = try fields.number(.generation, in: Self.numbers)
        rootMessages = try fields.value(.rootMessages, [Data].self)
        manifest = try fields.optional(.manifest, Data.self)
    }
}
