import Foundation
import PhraseBankUpdates

// MARK: - The trust state

/// The adapter of `BankStateStore`: the state's last two copies, each `state-<number>.json`, of schema 1
/// (`BankStateFileV1`). Each save takes a number above every other one there, so the newer copy is known by its name
/// alone, whatever can be read of it. The newest copy that reads is there until another is whole.
///
/// - A copy that is `damaged`, and one that is `unreadable` (it cannot be read now, or a newer version of the app wrote
///   it), are given in their place among the others. A save removes a damaged one, and never touches an unreadable one
///   (R12): while two copies are such, it throws.
/// - What is saved beside a copy that cannot be read is the newer one once that copy reads again, however often each of
///   the two is hidden in turn.
/// - It judges no signature: the keeper verifies every envelope at each load.
///
/// The composition makes one for the app, and the actor serves its calls one at a time.
public actor BankStateFiles: BankStateStore {
    private var folder: BankFolder

    /// - Parameter folder: the bank's own folder, which the bank's stores share. It is made at the first write.
    public init(folder: URL, protection: any BankFolderProtecting) {
        self.folder = BankFolder(folder, protection: protection)
    }

    public func load() async throws -> [StoredBankCopy] {
        try copies().compactMap { copy in
            switch copy.found {
            case .success(nil): nil
            case .success(let file?): .state(file.state)
            case .failure(.damaged): .damaged
            case .failure: .unreadable
            }
        }
    }

    public func save(_ state: StoredBankState) async throws {
        try folder.prepare()
        var states: [Copy] = []
        var hidden: [Copy] = []
        var refusal: BankDiskFailure?
        for copy in try copies() {
            switch copy.found {
            case .success(nil): break
            case .success: states.append(copy)
            case .failure(.damaged): try WholeFile.remove(copy.url)
            case .failure(let failure):
                hidden.append(copy)
                refusal = refusal ?? failure
            }
        }
        if hidden.count > 1, let refusal { throw refusal }
        // What an earlier save could not remove goes first, or the folder would grow.
        for copy in states.dropFirst(2) { try WholeFile.remove(copy.url) }
        states = Array(states.prefix(2))
        // No save gets to the last number, but a file made by hand could have it: it is then written over whole.
        let highest = max(states.first?.number ?? 0, hidden.first?.number ?? 0)
        let number = min(highest + 1, BankStateFileV1.numbers.upperBound)
        if let refusal, hidden.first?.number == number { throw refusal }
        try BankStateFileV1(state).write(to: url(number))
        // The state is whole and the newest from here on, so an older copy that stays does no harm.
        for copy in states where copy.number != number && (hidden.count == 1 || copy.number != states.first?.number) {
            WholeFile.discard(copy.url)
        }
    }

    /// A file with a copy's name. `found` is nil when it went meanwhile.
    private struct Copy {
        let number: Int
        let url: URL
        let found: Result<BankStateFileV1?, BankDiskFailure>
    }

    /// The copies, the newest first.
    private func copies() throws(BankDiskFailure) -> [Copy] {
        guard try folder.exists() else { return [] }
        return try WholeFile.names(in: folder.url).compactMap(BankStateFileV1.number(inName:)).sorted(by: >).map {
            let file = url($0)
            return Copy(
                number: $0, url: file, found: Result { () throws(BankDiskFailure) in try BankStateFileV1.read(file) })
        }
    }

    private func url(_ number: Int) -> URL {
        folder.url.appendingPathComponent(BankStateFileV1.name(number))
    }
}

/// The file of a state, schema 1: the envelopes as they came, in base 64. Its number is in its name, which every later
/// version keeps, so that it is known also when the file cannot be read.
struct BankStateFileV1: StoredFormat {
    static let version = 1
    /// The base 64 of the longest chain and the largest manifest takes 11.1 MiB.
    static let maxBytes = 12 * 1_024 * 1_024
    /// Far more saves than a device makes, and the generations that the signed messages may carry.
    static let numbers = 1...9_007_199_254_740_991

    let schemaVersion: Int
    let generation: Int
    let rootMessages: [Data]
    let manifest: Data?

    init(_ state: StoredBankState) {
        schemaVersion = Self.version
        generation = state.generation
        rootMessages = state.rootMessages
        manifest = state.manifest
    }

    var state: StoredBankState {
        StoredBankState(generation: generation, rootMessages: rootMessages, manifest: manifest)
    }

    static func name(_ number: Int) -> String { "state-\(number).json" }

    /// Nil for a name that no save gives, such as that of a write that did not end.
    static func number(inName name: String) -> Int? {
        guard name.hasPrefix("state-"), name.hasSuffix(".json"),
              let number = Int(name.dropFirst(6).dropLast(5)), numbers.contains(number), Self.name(number) == name
        else { return nil }
        return number
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case schemaVersion, generation, rootMessages, manifest
    }

    init(from decoder: any Decoder) throws {
        let fields = try StrictFields<CodingKeys>(decoder)
        schemaVersion = try fields.value(.schemaVersion, Int.self)
        generation = try fields.number(.generation, in: Self.numbers)
        rootMessages = try fields.value(.rootMessages, [Data].self)
        manifest = try fields.optional(.manifest, Data.self)
    }
}
