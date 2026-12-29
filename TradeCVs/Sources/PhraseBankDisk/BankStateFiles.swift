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
/// - While one is such, a save leaves a wide gap in the numbers (`BankStateFileV1.gap`), so that the hidden copy is the
///   older one when it reads again. Two different states with one number, which no save makes, are both `unreadable`,
///   since neither is known to be the newer.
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
        if states.count == 2, states[0].sequence == states[1].sequence, states[0] != states[1] {
            return [.unreadable, .unreadable]
        }
        return unreadable + states.sorted { $0.sequence > $1.sequence }.map { .state($0.state) }
    }

    public func save(_ state: StoredBankState) async throws {
        try folder.prepare()
        // The lowest is written over: no copy, then a damaged one, then the older state.
        var place: (url: URL, age: Int)?
        var newest: (url: URL, sequence: Int)?
        var refusal: BankDiskFailure?
        var writable: [URL] = []
        for copy in try copies() {
            let age: Int
            switch copy.found {
            case .success(nil): age = -2
            case .failure(.damaged): age = -1
            case .success(let state?):
                age = state.sequence
                if newest.map({ age > $0.sequence }) ?? true { newest = (copy.url, age) }
            case .failure(let failure):
                refusal = failure
                continue
            }
            if place.map({ age < $0.age }) ?? true { place = (copy.url, age) }
            writable.append(copy.url)
        }
        guard let place else { throw refusal ?? .unreadable }
        let step = refusal == nil ? 1 : BankStateFileV1.gap
        let sequence = (newest?.sequence ?? 0) + step
        if let newest, sequence > BankStateFileV1.numbers.upperBound {
            // No save gets here, but a file made by hand could, and no state would ever be saved again. The newest copy
            // is written over with its own number, once no other that reads can stand beside it.
            for other in writable where other != newest.url { try WholeFile.remove(other) }
            try BankStateFileV1(state, sequence: newest.sequence).write(to: newest.url)
        } else {
            try BankStateFileV1(state, sequence: sequence).write(to: place.url)
        }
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

/// The file of a state, schema 1: the envelopes as they came, in base 64, and `sequence`, higher at each save, which
/// tells the newer copy.
struct BankStateFileV1: StoredFormat {
    static let version = 1
    /// The base 64 of the longest chain and the largest manifest takes 11.1 MiB.
    static let maxBytes = 12 * 1_024 * 1_024
    /// What a save adds to the number while the other copy is hidden: more saves than a device makes, since that copy's
    /// number is not known, not even from the one there when it is damaged.
    static let gap = 1_000_000
    /// Far more saves than a device makes. The top value of what JSON holds exactly is refused.
    static let numbers = 1...9_007_199_254_740_990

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
