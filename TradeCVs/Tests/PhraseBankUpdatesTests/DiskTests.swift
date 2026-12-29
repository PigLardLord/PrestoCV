import Foundation
@testable import PhraseBankDisk
@testable import PhraseBankUpdates
import Synchronization
import Testing
import TradeCVs

// MARK: - A folder of the tests

/// A folder of its own for each test, removed with it.
private final class Scratch {
    let root: URL
    /// The folder of the bank, not made yet.
    var bank: URL { root.appendingPathComponent("Bank") }
    var files: URL { bank.appendingPathComponent("Files") }

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("bank-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        do { try FileManager.default.removeItem(at: root) } catch { print("left \(root.path)") }
    }

    func names(_ folder: URL) throws -> [String] {
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    func put(_ text: String, _ name: String) throws {
        try FileManager.default.createDirectory(at: bank, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: bank.appendingPathComponent(name))
    }

    func text(_ name: String) throws -> String {
        String(decoding: try Data(contentsOf: bank.appendingPathComponent(name)), as: UTF8.self)
    }

    // Each call is a new launch of the app over the same folder.
    var states: BankStateFiles { BankStateFiles(folder: bank, protection: Protection()) }
    var records: BankRecordFile { BankRecordFile(folder: bank, protection: Protection()) }
    var downloads: DownloadedBankFiles { DownloadedBankFiles(folder: bank, protection: Protection()) }
}

/// Counts the times the folder was protected, and fails when told to.
private final class Protection: BankFolderProtecting {
    let folders = Mutex<[String]>([])
    let fails: Bool

    init(fails: Bool = false) { self.fails = fails }

    func protect(_ folder: URL) throws {
        // It is applied to a folder that is there.
        _ = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        folders.withLock { $0.append(folder.lastPathComponent) }
        if fails { throw Broken() }
    }
}

private func state(_ number: UInt8, manifest: Data? = Data("{\"a/b\":\"è\"}".utf8)) -> StoredBankState {
    StoredBankState(generation: 1, rootMessages: [Data([number]), Data("root".utf8)], manifest: manifest)
}

private func bankHash(_ number: Int) throws -> BankHash { try #require(BankHash(hash(number))) }

// MARK: - What the ports promise

/// The promises of the ports, held by the stores on the disk and by the ones in memory that the other tests use.
@Suite("Phrase bank stores - the ports' contract")
struct StoreContractTests {
    private let scratch: Scratch

    init() throws { scratch = try Scratch() }

    @Test("The state's store gives its last two states, the newest first", arguments: [true, false])
    func states(onDisk: Bool) async throws {
        let store: any BankStateStore = onDisk ? scratch.states : InMemoryStates(Lifetime())
        #expect(try await store.load().isEmpty)
        try await store.save(state(1))
        #expect(try await store.load() == [.state(state(1))])
        try await store.save(state(2, manifest: nil))
        #expect(try await store.load() == [.state(state(2, manifest: nil)), .state(state(1))])
        try await store.save(state(3))
        #expect(try await store.load() == [.state(state(3)), .state(state(2, manifest: nil))])
    }

    @Test("The record's store gives what was last saved, and nothing once removed", arguments: [true, false])
    func records(onDisk: Bool) async throws {
        let store: any BankRecordStore = onDisk ? scratch.records : InMemoryRecords(Lifetime())
        #expect(try await store.load() == nil)
        let full = BankRefreshRecord(
            lastCheck: Date(timeIntervalSince1970: 1_800_000_000), lastSuccess: Date(timeIntervalSince1970: 0),
            setAside: [try bankHash(1): 7, try bankHash(2): 8])
        for record in [full, BankRefreshRecord(lastCheck: nil, lastSuccess: nil, setAside: [:])] {
            try await store.save(record)
            #expect(try await store.load() == record)
        }
        try await store.remove()
        #expect(try await store.load() == nil)
        try await store.remove()
    }

    @Test("The files' store gives a file by its hash, up to one byte over the limit", arguments: [true, false])
    func files(onDisk: Bool) async throws {
        let store: any BankFileStore = onDisk ? scratch.downloads : InMemoryFiles(Lifetime())
        let one = try bankHash(1), two = try bankHash(2)
        #expect(try await store.file(one, limit: 10) == nil)
        try await store.keepOnly([one])
        try await store.save(Data("first".utf8), as: one)
        try await store.save(Data("second".utf8), as: two)
        #expect(try await store.file(one, limit: 5) == Data("first".utf8))
        #expect(try await store.file(two, limit: 3) == Data("seco".utf8))
        try await store.save(Data("again".utf8), as: one)
        #expect(try await store.file(one, limit: 5) == Data("again".utf8))
        try await store.keepOnly([two, try bankHash(3)])
        #expect(try await store.file(one, limit: 5) == nil)
        #expect(try await store.file(two, limit: 6) == Data("second".utf8))
        try await store.keepOnly([])
        #expect(try await store.file(two, limit: 6) == nil)
    }
}

// MARK: - What only the disk does

@Suite("Phrase bank stores - the disk")
struct DiskTests {
    private let scratch: Scratch

    init() throws { scratch = try Scratch() }

    /// The state that a new launch reads first, by the number it was made with.
    private func newest() async throws -> UInt8? {
        for case .state(let state) in try await scratch.states.load() { return state.rootMessages.first?.first }
        return nil
    }

    // MARK: The state

    @Test("Each launch writes in place of the older of the two states")
    func turns() async throws {
        for number in 1...5 as ClosedRange<UInt8> {
            try await scratch.states.save(state(number))
            #expect(try await newest() == number)
        }
        #expect(try scratch.names(scratch.bank) == ["state-4.json", "state-5.json"])
        #expect(try await scratch.states.load() == [.state(state(5)), .state(state(4))])
    }

    @Test("A damaged copy is told, leaves the other, and is the one written over", arguments: [
        "", "{", "[]", #"{"schemaVersion":1}"#,
        #"{"schemaVersion":1,"generation":1,"rootMessages":[],"extra":1}"#,
        #"{"schemaVersion":1,"generation":1,"rootMessages":["?"]}"#,
        #"{"schemaVersion":1,"generation":1,"rootMessages":[],"manifest":null}"#,
        #"{"schemaVersion":1,"generation":0,"rootMessages":[]}"#,
        #"{"schemaVersion":1,"generation":9007199254740992,"rootMessages":[]}"#,
        #"{"schemaVersion":0,"generation":1,"rootMessages":[]}"#,
    ])
    func damagedState(text: String) async throws {
        try await scratch.states.save(state(1))
        try await scratch.states.save(state(2))
        try scratch.put(text, "state-2.json")
        #expect(try await scratch.states.load() == [.damaged, .state(state(1))])
        try await scratch.states.save(state(3))
        #expect(try await scratch.states.load() == [.state(state(3)), .state(state(1))])
    }

    @Test("A state file over its limit is not taken whole, and is damaged")
    func largeState() async throws {
        try scratch.put(String(repeating: " ", count: BankStateFileV1.maxBytes + 1), "state-1.json")
        #expect(try await scratch.states.load() == [.damaged])
    }

    @Test("The longest chain with the largest manifest is written and read back")
    func longestState() async throws {
        let message = Data(repeating: 0xFB, count: 256)
        let full = StoredBankState(
            generation: 1, rootMessages: Array(repeating: message, count: BankLimits.chain / 256),
            manifest: Data(repeating: 0xFF, count: BankLimits.manifest))
        try await scratch.states.save(full)
        #expect(try await scratch.states.load() == [.state(full)])
    }

    @Test("A state too large to be read back is not written")
    func tooLargeToWrite() async throws {
        try await scratch.states.save(state(1))
        let tooLarge = state(2, manifest: Data(count: BankStateFileV1.maxBytes))
        await #expect(throws: BankDiskFailure.wouldNotReadBack) { try await scratch.states.save(tooLarge) }
        #expect(try await scratch.states.load() == [.state(state(1))])
    }

    @Test("A state of a newer version is left as it is, and the other copy is written")
    func newerState() async throws {
        let newer = #"{"schemaVersion":2,"anything":true}"#
        try scratch.put(newer, "state-1.json")
        #expect(try await scratch.states.load() == [.unreadable])
        for number in 1...3 as ClosedRange<UInt8> { try await scratch.states.save(state(number)) }
        #expect(try await scratch.states.load() == [.state(state(3)), .unreadable])
        #expect(try scratch.names(scratch.bank) == ["state-1.json", "state-4.json"])
        #expect(try scratch.text("state-1.json") == newer)
        try scratch.put(newer, "state-4.json")
        await #expect(throws: BankDiskFailure.newerSchema(2)) { try await scratch.states.save(state(4)) }
        #expect(try scratch.text("state-4.json") == newer)
    }

    /// Hides a copy while `action` runs, by a link or a newer format in its place, and puts it back.
    private func hiding(_ name: String, newer: Bool, _ action: () async throws -> Void) async throws {
        let copy = scratch.bank.appendingPathComponent(name), aside = scratch.root.appendingPathComponent("aside.json")
        try FileManager.default.moveItem(at: copy, to: aside)
        if newer {
            try scratch.put(#"{"schemaVersion":2}"#, name)
        } else {
            try FileManager.default.createSymbolicLink(at: copy, withDestinationURL: aside)
        }
        try await action()
        try FileManager.default.removeItem(at: copy)
        try FileManager.default.moveItem(at: aside, to: copy)
    }

    @Test("What is saved while the other copy cannot be read is the newer one once it reads again",
          arguments: [true, false], [false, true])
    func hiddenCopy(newer: Bool, besideDamaged: Bool) async throws {
        for number in 1...3 as ClosedRange<UInt8> { try await scratch.states.save(state(number)) }
        if besideDamaged { try scratch.put("{", "state-2.json") }
        try await hiding("state-3.json", newer: newer) { try await scratch.states.save(state(4)) }
        #expect(try await scratch.states.load() == [.state(state(4)), .state(state(3))])
    }

    @Test("With each copy hidden in turn, and no save while both read, the last saved is still the newest",
          arguments: [true, false])
    func hiddenInTurn(newer: Bool) async throws {
        for number in 1...2 as ClosedRange<UInt8> { try await scratch.states.save(state(number)) }
        // The older one is hidden first, for several saves, so that the other gets far above it.
        try await hiding("state-1.json", newer: newer) {
            for number in 3...6 as ClosedRange<UInt8> { try await scratch.states.save(state(number)) }
        }
        #expect(try scratch.names(scratch.bank) == ["state-1.json", "state-6.json"])
        try await hiding("state-6.json", newer: newer) { try await scratch.states.save(state(7)) }
        #expect(try await scratch.states.load() == [.state(state(7)), .state(state(6))])
        try await hiding("state-7.json", newer: newer) {
            // The hidden one is told in its place, as the newest.
            let found = try await scratch.states.load()
            #expect(found == [.unreadable, .state(state(6))])
        }
    }

    @Test("With the floor lost, a state hidden for now is waited for: the site cannot replay the one before it",
          arguments: [true, false])
    func hiddenWithTheFloorLost(newer: Bool) async throws {
        let device = try Device()
        // Each call is a new launch of the app over the same folder.
        var keeper: BankTrustKeeper { device.keeper(states: scratch.states, floors: device.floors) }
        for version in [6, 7] {
            device.publish(epoch: 1, version: version, [version])
            _ = try await keeper.refresh()
        }
        device.floors.isDamaged.withLock { $0 = true }
        device.publish(epoch: 1, version: 6, [6])
        try await hiding("state-2.json", newer: newer) {
            await #expect(throws: BankTrustError.floorUnreadable) { try await keeper.refresh() }
        }
        let replayed = try await keeper.refresh()
        #expect(replayed.files == nil)
        #expect(replayed.faults == [.floorDamaged, .manifestRefused(.belowFloor)])

        // One that will never read is not waited for.
        try scratch.put("{", "state-2.json")
        #expect(try await keeper.refresh().files == [6])
    }

    @Test("A third copy, left by a save that ended before it could remove it, does no harm and goes at the next one")
    func leftover() async throws {
        for number in 1...2 as ClosedRange<UInt8> { try await scratch.states.save(state(number)) }
        let oldest = try scratch.text("state-1.json")
        try await scratch.states.save(state(3))
        try scratch.put(oldest, "state-1.json")
        #expect(try await scratch.states.load() == [.state(state(3)), .state(state(2)), .state(state(1))])
        try await scratch.states.save(state(4))
        #expect(try scratch.names(scratch.bank) == ["state-3.json", "state-4.json"])
    }

    @Test("Only a name that a save gives is that of a copy", arguments: [
        "state-0.json", "state-01.json", "state-+1.json", "state--1.json", "state-a.json", "state-.json",
        "state-1.json.partial", "state-9007199254740992.json", "state-99999999999999999999.json", "other-1.json",
    ])
    func otherNames(name: String) async throws {
        try scratch.put(#"{"schemaVersion":1,"generation":1,"rootMessages":[]}"#, name)
        #expect(try await scratch.states.load().isEmpty)
        #expect(BankStateFileV1.number(inName: name) == nil)
    }

    @Test("A state with the last number, or near it, stops no later save", arguments: [
        (9_007_199_254_740_991, 1), (9_007_199_254_740_990, 9_007_199_254_740_989), (9_007_199_254_740_990, 5),
    ], [false, true])
    func lastNumber(numbers: (Int, Int), hidden: Bool) async throws {
        let empty = #"{"schemaVersion":1,"generation":1,"rootMessages":[]}"#
        try scratch.put(empty, "state-\(numbers.0).json")
        try scratch.put(hidden ? #"{"schemaVersion":2}"# : empty, "state-\(numbers.1).json")
        for number in 1...4 as ClosedRange<UInt8> {
            try await scratch.states.save(state(number))
            #expect(try await newest() == number)
        }
    }

    @Test("A hidden copy with the last number is never written over")
    func hiddenLastNumber() async throws {
        let newer = #"{"schemaVersion":2}"#, name = "state-9007199254740991.json"
        try scratch.put(newer, name)
        await #expect(throws: BankDiskFailure.newerSchema(2)) { try await scratch.states.save(state(1)) }
        #expect(try scratch.text(name) == newer)
    }

    // MARK: The record

    @Test("The record keeps whole seconds, rounded down, so that no time is later than the one given")
    func wholeSeconds() async throws {
        let time = Date(timeIntervalSince1970: 1_800_000_000.9)
        try await scratch.records.save(BankRefreshRecord(lastCheck: time, lastSuccess: nil, setAside: [:]))
        #expect(try await scratch.records.load()?.lastCheck == Date(timeIntervalSince1970: 1_800_000_000))
    }

    @Test("A damaged record throws, and the next save writes over it", arguments: [
        "", "{", #"{"schemaVersion":1}"#, #"{"schemaVersion":1,"setAside":[],"market":"it-IT"}"#,
        #"{"schemaVersion":1,"setAside":[],"lastCheck":null}"#, #"{"schemaVersion":1,"setAside":[],"lastCheck":-1}"#,
        #"{"schemaVersion":1,"setAside":[],"lastCheck":1.5}"#,
        #"{"schemaVersion":1,"setAside":[{"sha256":"AB","build":1}]}"#,
        """
        {"schemaVersion":1,"setAside":[\
        {"sha256":"0000000000000000000000000000000000000000000000000000000000000001","build":1},\
        {"sha256":"0000000000000000000000000000000000000000000000000000000000000001","build":2}]}
        """,
        """
        {"schemaVersion":1,"setAside":[\
        {"sha256":"0000000000000000000000000000000000000000000000000000000000000001","build":1,"part":"open"}]}
        """,
    ])
    func damagedRecord(text: String) async throws {
        try scratch.put(text, "refresh.json")
        await #expect(throws: BankDiskFailure.damaged) { try await scratch.records.load() }
        let empty = BankRefreshRecord(lastCheck: nil, lastSuccess: nil, setAside: [:])
        try await scratch.records.save(empty)
        #expect(try await scratch.records.load() == empty)
    }

    @Test("A record of a newer version is left as it is by a save, and removed by an erasure")
    func newerRecord() async throws {
        try scratch.put(#"{"schemaVersion":2}"#, "refresh.json")
        await #expect(throws: BankDiskFailure.newerSchema(2)) { try await scratch.records.load() }
        let record = BankRefreshRecord(lastCheck: nil, lastSuccess: nil, setAside: [:])
        await #expect(throws: BankDiskFailure.newerSchema(2)) { try await scratch.records.save(record) }
        try scratch.put("{", "refresh.json.partial")
        try await scratch.records.remove()
        #expect(try scratch.names(scratch.bank).isEmpty)
    }

    // MARK: The files

    @Test("A file has its hash for a name, and what a killed process left is gone with the next clean-up")
    func names() async throws {
        let one = try bankHash(1), two = try bankHash(2)
        try await scratch.downloads.save(Data("first".utf8), as: one)
        #expect(try scratch.names(scratch.files) == [one.hex + ".json"])
        let half = scratch.files.appendingPathComponent(two.hex + ".json.partial")
        try Data("hal".utf8).write(to: half)
        #expect(try await scratch.downloads.file(two, limit: 10) == nil)
        try await scratch.downloads.save(Data("second".utf8), as: two)
        #expect(try await scratch.downloads.file(two, limit: 10) == Data("second".utf8))
        try Data("hal".utf8).write(to: half)
        try FileManager.default.createDirectory(
            at: scratch.files.appendingPathComponent("folder/inside"), withIntermediateDirectories: true)
        try await scratch.downloads.keepOnly([two])
        #expect(try scratch.names(scratch.files) == [two.hex + ".json"])
    }

    @Test("The clean-up of the files leaves the state and the record")
    func cleanUp() async throws {
        try await scratch.states.save(state(1))
        try await scratch.records.save(BankRefreshRecord(lastCheck: nil, lastSuccess: nil, setAside: [:]))
        try await scratch.downloads.save(Data("first".utf8), as: try bankHash(1))
        try await scratch.downloads.keepOnly([])
        #expect(try scratch.names(scratch.files).isEmpty)
        #expect(try scratch.names(scratch.bank) == ["Files", "refresh.json", "state-1.json"])
    }

    @Test("The clean-up goes on past what it cannot remove, and then throws",
          .enabled(if: NSUserName() != "root", "root removes anything"))
    func stuckCleanUp() async throws {
        for number in 1...8 { try await scratch.downloads.save(Data("a".utf8), as: try bankHash(number)) }
        let stuck = scratch.files.appendingPathComponent("stuck")
        try FileManager.default.createDirectory(
            at: stuck.appendingPathComponent("inside"), withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: stuck.path)
        defer {
            do {
                try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: stuck.path)
            } catch { Issue.record(error) }
        }
        await #expect(throws: BankDiskFailure.self) { try await scratch.downloads.keepOnly([]) }
        #expect(try scratch.names(scratch.files) == ["stuck"])
    }

    // MARK: Links, and what is in the way

    @Test("A link in place of a file is never read through, nor written through")
    func linkedFile() async throws {
        let outside = scratch.root.appendingPathComponent("outside.json")
        try Data("outside".utf8).write(to: outside)
        let one = try bankHash(1)
        try await scratch.downloads.save(Data("first".utf8), as: one)
        let link = scratch.files.appendingPathComponent(one.hex + ".json")
        try FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
        try FileManager.default.createSymbolicLink(
            at: link.appendingPathExtension("partial"), withDestinationURL: outside)
        await #expect(throws: BankDiskFailure.unreadable) { try await scratch.downloads.file(one, limit: 10) }
        try await scratch.downloads.save(Data("again".utf8), as: one)
        #expect(try await scratch.downloads.file(one, limit: 10) == Data("again".utf8))
        #expect(try Data(contentsOf: outside) == Data("outside".utf8))
    }

    @Test("A link in place of the folder is never gone through")
    func linkedFolder() async throws {
        let outside = scratch.root.appendingPathComponent("Outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try Data("kept".utf8).write(to: outside.appendingPathComponent("refresh.json"))
        try FileManager.default.createSymbolicLink(at: scratch.bank, withDestinationURL: outside)
        await #expect(throws: BankDiskFailure.notAFolder) { try await scratch.states.load() }
        await #expect(throws: BankDiskFailure.notAFolder) { try await scratch.states.save(state(1)) }
        await #expect(throws: BankDiskFailure.notAFolder) { try await scratch.records.remove() }
        let one = try bankHash(1)
        await #expect(throws: BankDiskFailure.notAFolder) { try await scratch.downloads.save(Data(), as: one) }
        await #expect(throws: BankDiskFailure.notAFolder) { try await scratch.downloads.keepOnly([]) }
        #expect(try scratch.names(outside) == ["refresh.json"])
    }

    @Test("A link in place of the files' folder is removed as itself")
    func linkedFiles() async throws {
        let outside = scratch.root.appendingPathComponent("Outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try Data("kept".utf8).write(to: outside.appendingPathComponent("a.json"))
        try FileManager.default.createDirectory(at: scratch.bank, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: scratch.files, withDestinationURL: outside)
        let one = try bankHash(1)
        await #expect(throws: BankDiskFailure.notAFolder) { try await scratch.downloads.file(one, limit: 1) }
        await #expect(throws: BankDiskFailure.notAFolder) { try await scratch.downloads.save(Data(), as: one) }
        try await scratch.downloads.keepOnly([one])
        #expect(try scratch.names(scratch.bank).isEmpty)
        #expect(try scratch.names(outside) == ["a.json"])
        try await scratch.downloads.save(Data("first".utf8), as: one)
        #expect(try await scratch.downloads.file(one, limit: 5) == Data("first".utf8))
    }

    @Test("A write that fails leaves the file there, and nothing beside it",
          .enabled(if: NSUserName() != "root", "root writes anywhere"))
    func failedWrite() async throws {
        try await scratch.states.save(state(1))
        try await scratch.records.save(BankRefreshRecord(lastCheck: nil, lastSuccess: nil, setAside: [:]))
        let before = try scratch.text("refresh.json")
        func permit(_ mode: Int) throws {
            try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: scratch.bank.path)
        }
        try permit(0o500)
        defer { do { try permit(0o700) } catch { Issue.record(error) } }
        let record = BankRefreshRecord(lastCheck: Date(timeIntervalSince1970: 9), lastSuccess: nil, setAside: [:])
        await #expect(throws: BankDiskFailure.self) { try await scratch.records.save(record) }
        await #expect(throws: BankDiskFailure.self) { try await scratch.states.save(state(2)) }
        await #expect(throws: BankDiskFailure.self) { try await scratch.records.remove() }
        #expect(try scratch.text("refresh.json") == before)
        #expect(try await newest() == 1)
        #expect(try scratch.names(scratch.bank) == ["refresh.json", "state-1.json"])
    }

    @Test("A folder in the way of a write's own file is cleared, so that no write fails for ever")
    func blockedPartial() async throws {
        for name in ["state-1.json.partial/x", "state-2.json.partial/x", "refresh.json.partial/x"] {
            try FileManager.default.createDirectory(
                at: scratch.bank.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        for number in 1...2 as ClosedRange<UInt8> { try await scratch.states.save(state(number)) }
        try await scratch.records.save(BankRefreshRecord(lastCheck: nil, lastSuccess: nil, setAside: [:]))
        #expect(try scratch.names(scratch.bank) == ["refresh.json", "state-1.json", "state-2.json"])
    }

    @Test("A folder in place of a file is cleared by the next write, and what a link in it points to stays")
    func folderInTheWay() async throws {
        let one = try bankHash(1), outside = scratch.root.appendingPathComponent("Outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try Data("kept".utf8).write(to: outside.appendingPathComponent("a.json"))
        for name in ["Files/\(one.hex).json", "state-1.json", "state-2.json", "refresh.json"] {
            let folder = scratch.bank.appendingPathComponent(name)
            try FileManager.default.createDirectory(
                at: folder.appendingPathComponent("inside"), withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(
                at: folder.appendingPathComponent("link"), withDestinationURL: outside)
        }
        await #expect(throws: BankDiskFailure.damaged) { try await scratch.downloads.file(one, limit: 5) }
        #expect(try await scratch.states.load() == [.damaged, .damaged])
        await #expect(throws: BankDiskFailure.damaged) { try await scratch.records.load() }

        try await scratch.downloads.save(Data("first".utf8), as: one)
        for number in 1...2 as ClosedRange<UInt8> { try await scratch.states.save(state(number)) }
        let record = BankRefreshRecord(lastCheck: nil, lastSuccess: nil, setAside: [one: 7])
        try await scratch.records.save(record)
        #expect(try await scratch.downloads.file(one, limit: 5) == Data("first".utf8))
        #expect(try await scratch.states.load() == [.state(state(2)), .state(state(1))])
        #expect(try await scratch.records.load() == record)
        #expect(try scratch.names(outside) == ["a.json"])
    }

    @Test("When the new bytes cannot take the file's name they do not stay beside it",
          .enabled(if: NSUserName() != "root", "root removes anything"))
    func failedRename() async throws {
        let one = try bankHash(1), blocked = scratch.files.appendingPathComponent(one.hex + ".json")
        // A folder in place of the file, which cannot be cleared.
        try FileManager.default.createDirectory(
            at: blocked.appendingPathComponent("inside"), withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: blocked.path)
        defer {
            do {
                try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: blocked.path)
            } catch { Issue.record(error) }
        }
        await #expect(throws: BankDiskFailure.self) { try await scratch.downloads.save(Data("first".utf8), as: one) }
        #expect(try scratch.names(scratch.files) == [one.hex + ".json"])
    }

    // MARK: The backup and the protection

    @Test("The folder is protected before the first write of each launch, and once")
    func protected() async throws {
        for _ in 1...2 {
            let protection = Protection()
            let store = DownloadedBankFiles(folder: scratch.bank, protection: protection)
            _ = try await store.file(try bankHash(1), limit: 1)
            #expect(protection.folders.withLock { $0.isEmpty })
            try await store.save(Data("a".utf8), as: try bankHash(1))
            try await store.save(Data("b".utf8), as: try bankHash(2))
            #expect(protection.folders.withLock { $0 } == ["Bank"])
        }
    }

    #if canImport(Darwin)
    @Test("The system's protection keeps the folder out of the backup")
    func outOfTheBackup() async throws {
        let store = DownloadedBankFiles(folder: scratch.bank, protection: SystemBankFolderProtection())
        try await store.save(Data("a".utf8), as: try bankHash(1))
        let folder = URL(fileURLWithPath: scratch.bank.path, isDirectory: true)
        #expect(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }
    #endif

    @Test("Nothing is written in a folder that cannot be protected")
    func notProtected() async throws {
        let protection = Protection(fails: true)
        let states = BankStateFiles(folder: scratch.bank, protection: protection)
        let records = BankRecordFile(folder: scratch.bank, protection: protection)
        let files = DownloadedBankFiles(folder: scratch.bank, protection: protection)
        let record = BankRefreshRecord(lastCheck: nil, lastSuccess: nil, setAside: [:]), one = try bankHash(1)
        for _ in 1...2 {
            await #expect(throws: BankDiskFailure.folderNotPrepared) { try await states.save(state(1)) }
            await #expect(throws: BankDiskFailure.folderNotPrepared) { try await records.save(record) }
            await #expect(throws: BankDiskFailure.folderNotPrepared) { try await files.save(Data(), as: one) }
        }
        #expect(try scratch.names(scratch.bank).isEmpty)
    }

    // MARK: The whole refresh over the disk

    @Test("Over the disk too, a process ended before any of its writes leaves lines, and the next start does the rest")
    func refreshOverTheDisk() async throws {
        var writes = 0, ended = true
        while ended {
            let scratch = try Scratch()
            var device = try Device()
            device.bundle(ServedFile("Inclusa"))
            let first = ServedFile("Prima", revision: 2), next = ServedFile("Seconda", revision: 3)
            func launch(_ lifetime: Lifetime) -> (PhraseBankRefresher, PhraseBankReader) {
                let files = MortalFiles(store: scratch.downloads, lifetime: lifetime)
                let keeper = device.keeper(
                    states: MortalStates(store: scratch.states, lifetime: lifetime),
                    floors: MortalFloors(store: device.floors, lifetime: lifetime))
                let refresher = PhraseBankRefresher(
                    keeper: keeper, site: device.site, files: files,
                    records: MortalRecords(store: scratch.records, lifetime: lifetime), baseline: device.baseline,
                    clock: device.clock, build: 7, cryptography: StandInCryptography())
                let reader = PhraseBankReader(
                    keeper: keeper, files: files, baseline: device.baseline, build: 7,
                    cryptography: StandInCryptography())
                return (refresher, reader)
            }
            device.publish(version: 6, first)
            _ = try await launch(Lifetime()).0.refresh(markets: [.italy])
            device.publish(version: 7, next, first)
            device.clock.advance(100_000)
            let lifetime = Lifetime()
            lifetime.left.withLock { $0 = writes }
            do {
                _ = try await launch(lifetime).0.refresh(markets: [.italy])
                ended = false
            } catch is CancellationError {}
            let found = try await launch(Lifetime()).1.bank(of: .italy)
            #expect(found.files.count == 1, "ended before write \(writes)")
            let (refresher, reader) = launch(Lifetime())
            _ = try await refresher.refresh(markets: [.italy])
            #expect(try await reader.bank(of: .italy).files.map(\.entry.hash) == [next.hash])
            #expect(try scratch.names(scratch.files) == [next.hash.hex + ".json"])
            writes += 1
        }
        #expect(writes > 4)
    }
}

// MARK: - Stores of a process that may end

private struct MortalStates: BankStateStore {
    let store: any BankStateStore
    let lifetime: Lifetime
    func load() async throws -> [StoredBankCopy] { try await store.load() }
    func save(_ state: StoredBankState) async throws {
        try lifetime.write()
        try await store.save(state)
    }
}

private struct MortalFloors: BankFloorStore {
    let store: any BankFloorStore
    let lifetime: Lifetime
    func load() async throws -> StoredBankFloor? { try await store.load() }
    func save(_ floor: KeptBankFloor) async throws {
        try lifetime.write()
        try await store.save(floor)
    }
}

private struct MortalRecords: BankRecordStore {
    let store: any BankRecordStore
    let lifetime: Lifetime
    func load() async throws -> BankRefreshRecord? { try await store.load() }
    func save(_ record: BankRefreshRecord) async throws {
        try lifetime.write()
        try await store.save(record)
    }
    func remove() async throws { try await store.remove() }
}

private struct MortalFiles: BankFileStore {
    let store: any BankFileStore
    let lifetime: Lifetime
    func file(_ hash: BankHash, limit: Int) async throws -> Data? { try await store.file(hash, limit: limit) }
    func save(_ bytes: Data, as hash: BankHash) async throws {
        try lifetime.write()
        try await store.save(bytes, as: hash)
    }
    func keepOnly(_ hashes: Set<BankHash>) async throws {
        try lifetime.write()
        try await store.keepOnly(hashes)
    }
}
