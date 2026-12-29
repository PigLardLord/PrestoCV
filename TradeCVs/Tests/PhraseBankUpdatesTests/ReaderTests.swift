import Foundation
@testable import PhraseBankUpdates
import Testing
import TradeCVs

/// The files of a market the app reads its lines from, with nothing asked of the site.
@Suite("Phrase bank updates - the reading side")
struct ReaderTests {
    var device: Device
    let bundled = ServedFile("Inclusa")
    let newer = ServedFile("Nuova", revision: 2)

    init() throws {
        device = try Device()
        device.bundle(bundled)
    }

    /// The files read by a new launch of the app.
    private func read(_ market: Market = .italy) async throws -> MarketBank {
        try await device.reader(device.keeper).bank(of: market)
    }

    /// Accepts a manifest of these files, without taking the files.
    private func accept(version: Int, _ files: ServedFile...) async throws {
        device.site.serve(manifest: device.manifest(epoch: 1, version: version, files))
        try await device.start()
    }

    @Test("With no download the bundled files are read, the curated one first, and nothing is asked of the site")
    mutating func bundleAlone() async throws {
        let open = ServedFile("Pubblica", part: .open)
        device.bundle(open, bundled, ServedFile("Deutsch", market: .germany))
        let bank = try await read()
        #expect(bank.files.map(\.entry.hash) == [bundled.hash, open.hash])
        #expect(bank.files.first?.file.trades.map(\.id) == ["cook"])
        #expect(bank.refused.isEmpty && bank.faults.isEmpty)
        #expect(device.site.requests.isEmpty)
    }

    @Test("A downloaded file the list names is read before the bundled one")
    func downloaded() async throws {
        try await accept(version: 6, newer, bundled)
        #expect(try await read().files.map(\.entry.hash) == [bundled.hash])
        device.files.put(newer)
        #expect(try await read().files.map(\.entry.hash) == [newer.hash])
    }

    @Test("A file the list no longer names is never read, downloaded or bundled")
    func withdrawn() async throws {
        try await accept(version: 6, newer)
        device.files.put(ServedFile("Vecchia"), bundled)
        let bank = try await read()
        #expect(bank.files.isEmpty)
        #expect(device.files.reads.withLock { Set($0) } == [newer.hash])
    }

    @Test("A stop leaves the bundled files it names, and no downloaded one")
    func stopped() async throws {
        try await accept(version: 6, newer, bundled)
        device.files.put(newer)
        device.serveStop(epoch: 2, approving: bundled)
        try await device.start()
        #expect(try await read().files.map(\.entry.hash) == [bundled.hash])
        device.serveStop(epoch: 3, approving: newer)
        try await device.start()
        #expect(try await read().files.isEmpty)
    }

    @Test("With no list that stands at the floor there is no line, whatever is on the disk")
    func belowTheFloor() async throws {
        try await accept(version: 6, newer, bundled)
        device.files.put(newer)
        device.loseState()
        #expect(try await read().files.isEmpty)
    }

    @Test("Bytes that are not the entry's give way to the next file and are reported")
    func damaged() async throws {
        try await accept(version: 6, newer, bundled)
        device.files.held.withLock { $0[newer.hash] = newer.bytes.dropLast() }
        let bank = try await read()
        #expect(bank.files.map(\.entry.hash) == [bundled.hash])
        #expect(bank.refused.map(\.refusal) == [.notReceived])
    }

    @Test("A bundled file that is damaged gives way to a whole download of it")
    mutating func damagedBundle() async throws {
        device.bundledContent = []
        device.files.put(bundled)
        #expect(try await read().files.map(\.entry.hash) == [bundled.hash])
        let entry = bundled.entry
        device.bundledContent = [ServedFile(damaged: entry, bundled.bytes.dropLast())]
        #expect(try await read().files.map(\.entry.hash) == [bundled.hash])
        device.files.held.withLock { $0 = [:] }
        #expect(try await read().files.isEmpty)
    }

    @Test("A disk that cannot be read leaves the bundled files, and a cancellation passes through")
    func brokenDisk() async throws {
        try await accept(version: 6, newer, bundled)
        device.files.failure.withLock { $0 = Broken() }
        #expect(try await read().files.map(\.entry.hash) == [bundled.hash])
        device.files.failure.withLock { $0 = CancellationError() }
        await #expect(throws: CancellationError.self) { try await read() }
    }

    @Test("A file for a newer build gives way to the next one")
    func newerBuild() async throws {
        let later = ServedFile("Futura", revision: 3, build: 8)
        try await accept(version: 6, later, bundled)
        device.files.put(later)
        let bank = try await read()
        #expect(bank.files.map(\.entry.hash) == [bundled.hash])
        #expect(bank.refused.isEmpty)
    }

    @Test("A read that a refresh overtakes, whose files are replaced under it, reads the new ones")
    func overtaken() async throws {
        let old = ServedFile("Vecchia", revision: 1)
        try await accept(version: 6, newer, old)
        device.files.put(old)
        // The read finds no newer file; before it comes to the older one the refresh has kept the newer and removed it.
        let files = device.files, newer = newer
        files.beforeRead.withLock { action in
            action = {
                files.beforeRead.withLock { $0 = { files.held.withLock { $0 = [newer.hash: newer.bytes] } } }
            }
        }
        #expect(try await read().files.map(\.entry.hash) == [newer.hash])
    }

    @Test("A read during a refresh answers without waiting for the site")
    func duringRefresh() async throws {
        let gate = Gate()
        device.site.gate.withLock { $0 = gate }
        device.publish(version: 6, newer)
        let keeper = device.keeper
        let refresh = Task { try await keeper.refresh() }
        await gate.arrived()
        // Were the read to wait for the site, this would let it end, with no file.
        let hangGuard = Task {
            try await Task.sleep(for: .seconds(3))
            await gate.open()
        }
        let files = try await device.reader(keeper).bank(of: .italy).files
        #expect(files.map(\.entry.hash) == [bundled.hash])
        hangGuard.cancel()
        await gate.open()
        _ = try await refresh.value
    }

    @Test("Without a trust state the read throws, so that the app offers no line")
    mutating func noTrust() async throws {
        device.bundle = nil
        await #expect(throws: BankTrustError.bundle(nil)) { try await read() }
    }
}
