import Foundation
@testable import PhraseBankKeychain
import PhraseBankUpdates
import Synchronization
import Testing

/// The item in memory, with the codes of the keychain.
final class InMemoryItem: KeychainItem {
    struct State {
        var value: Data?
        /// The code that a call gives instead of doing its work.
        var readFailure: Int32?
        var writeFailure: Int32?
        var calls: [String] = []
    }
    let state = Mutex(State())

    init(_ value: Data? = nil) { state.withLock { $0.value = value } }

    func read() -> (status: Int32, value: Data?) {
        state.withLock { state in
            if let failure = state.readFailure { return (failure, nil) }
            return state.value.map { (0, $0) } ?? (-25_300, nil)
        }
    }

    func add(_ value: Data) -> Int32 { write(value, "add", whenThere: false, otherwise: -25_299) }
    func update(_ value: Data) -> Int32 { write(value, "update", whenThere: true, otherwise: -25_300) }

    private func write(_ value: Data, _ call: String, whenThere: Bool, otherwise: Int32) -> Int32 {
        state.withLock { state in
            state.calls.append(call)
            if let failure = state.writeFailure { return failure }
            guard (state.value != nil) == whenThere else { return otherwise }
            state.value = value
            return 0
        }
    }

    var value: Data? { state.withLock { $0.value } }
    var calls: [String] { state.withLock { $0.calls } }
}

/// A floor of the tests, told apart by its version; version 0 is that of a stop.
func floor(_ version: Int, epoch: Int = 2, generation: Int = 1) throws -> KeptBankFloor {
    let hash = version == 0 ? nil : BankHash(String(repeating: "0a", count: 32))
    return KeptBankFloor(
        generation: generation, floor: try #require(BankFloor(epoch: epoch, version: version, fingerprint: hash)))
}

/// Row 7 of the trust table and section 6 of ADR 0048, for the store of the floor.
@Suite("Phrase bank keychain - the floor's item")
struct KeychainBankFloorsTests {
    private let written = #"{"epoch":2,"fingerprint":"\#(String(repeating: "0a", count: 32))","#
        + #""generation":1,"schemaVersion":1,"version":7}"#

    @Test("There is none until the first is written, and each write takes the place of the one before")
    func writes() async throws {
        let item = InMemoryItem(), floors = KeychainBankFloors(item: item)
        #expect(try await floors.load() == nil)
        for kept in [try floor(7), try floor(0, epoch: 3), try floor(1, epoch: 1, generation: 2)] {
            try await floors.save(kept)
            #expect(try await floors.load() == .kept(kept))
            #expect(try await KeychainBankFloors(item: item).load() == .kept(kept))
        }
        #expect(item.calls == ["add", "update", "update"])
    }

    @Test("The bytes of schema 1 are these")
    func format() async throws {
        let item = InMemoryItem()
        try await KeychainBankFloors(item: item).save(try floor(7))
        #expect(item.value == Data(written.utf8))
        let stop = InMemoryItem()
        try await KeychainBankFloors(item: stop).save(try floor(0))
        #expect(stop.value == Data(#"{"epoch":2,"generation":1,"schemaVersion":1,"version":0}"#.utf8))
    }

    @Test("Bytes that are not exactly what a save writes are a damaged floor, which a save writes over", arguments: [
        "", "{", "[]", "null", "floor", #"{"schemaVersion":"1"}"#, #"{"schemaVersion":1}"#,
        #"{"epoch":2,"generation":1,"schemaVersion":1,"version":7}"#,
        #"{"epoch":2,"fingerprint":null,"generation":1,"schemaVersion":1,"version":0}"#,
        #"{"epoch":2,"fingerprint":"0A","generation":1,"schemaVersion":1,"version":7}"#,
        #"{"epoch":2,"fingerprint":"0A","generation":1,"schemaVersion":1,"version":0}"#,
        #"{"epoch":2,"extra":1,"generation":1,"schemaVersion":1,"version":0}"#,
        #"{"epoch":2,"epoch":3,"generation":1,"schemaVersion":1,"version":0}"#,
        #"{"generation":1,"epoch":2,"schemaVersion":1,"version":0}"#,
        #"{"epoch":2,"generation":1,"schemaVersion":1,"version":0} "#,
        #"{"epoch":0,"generation":1,"schemaVersion":1,"version":0}"#,
        #"{"epoch":2,"generation":0,"schemaVersion":1,"version":0}"#,
        #"{"epoch":2,"generation":1,"schemaVersion":1,"version":-1}"#,
        #"{"epoch":2.5,"generation":1,"schemaVersion":1,"version":0}"#,
        #"{"epoch":2,"generation":1,"schemaVersion":0,"version":0}"#,
        #"{"epoch":9007199254740992,"generation":1,"schemaVersion":1,"version":0}"#,
    ])
    func damaged(text: String) async throws {
        let item = InMemoryItem(Data(text.utf8)), floors = KeychainBankFloors(item: item)
        #expect(try await floors.load() == .damaged)
        try await floors.save(try floor(7))
        #expect(try await floors.load() == .kept(try floor(7)))
        #expect(item.calls == ["update"])
    }

    @Test("An item that the keychain cannot decode is damaged, and written over in place")
    func undecodable() async throws {
        let item = InMemoryItem(Data(written.utf8)), floors = KeychainBankFloors(item: item)
        item.state.withLock { $0.readFailure = -26_275 }
        #expect(try await floors.load() == .damaged)
        try await floors.save(try floor(8))
        #expect(item.calls == ["update"])
    }

    @Test("A floor that cannot be read now throws, and is not written over", arguments: [
        (-25_308, BankKeychainFailure.locked), (-34_018, .refused(-34_018)), (-25_291, .refused(-25_291)),
        (-25_293, .refused(-25_293)), (-50, .refused(-50)),
    ] as [(Int32, BankKeychainFailure)])
    func unreadableNow(status: Int32, failure: BankKeychainFailure) async throws {
        let item = InMemoryItem(Data(written.utf8)), floors = KeychainBankFloors(item: item)
        item.state.withLock { $0.readFailure = status }
        await #expect(throws: failure) { try await floors.load() }
        await #expect(throws: failure) { try await floors.save(try floor(9)) }
        #expect(item.calls.isEmpty)
        item.state.withLock { $0.readFailure = nil }
        #expect(try await floors.load() == .kept(try floor(7)))
    }

    @Test("A floor of a newer version of the app throws, and is left as it is")
    func newerSchema() async throws {
        let newer = Data(#"{"schemaVersion":2,"anything":true}"#.utf8)
        let item = InMemoryItem(newer), floors = KeychainBankFloors(item: item)
        await #expect(throws: BankKeychainFailure.newerSchema(2)) { try await floors.load() }
        await #expect(throws: BankKeychainFailure.newerSchema(2)) { try await floors.save(try floor(9)) }
        #expect(item.value == newer)
        #expect(item.calls.isEmpty)
    }

    @Test("A write that fails leaves the floor that was there", arguments: [
        (-25_308, BankKeychainFailure.locked), (-34_018, .refused(-34_018)), (-25_299, .refused(-25_299)),
    ] as [(Int32, BankKeychainFailure)])
    func failedWrite(status: Int32, failure: BankKeychainFailure) async throws {
        for value in [nil, Data(written.utf8)] {
            let item = InMemoryItem(value), floors = KeychainBankFloors(item: item)
            item.state.withLock { $0.writeFailure = status }
            await #expect(throws: failure) { try await floors.save(try floor(9)) }
            #expect(item.value == value)
            #expect(item.calls.count == 1)
        }
    }

    @Test("What would not read back is never written")
    func wouldNotReadBack() async throws {
        let item = InMemoryItem(), floors = KeychainBankFloors(item: item)
        let kept = try floor(7, generation: 0)
        await #expect(throws: BankKeychainFailure.wouldNotReadBack) { try await floors.save(kept) }
        #expect(item.calls.isEmpty)
    }
}
