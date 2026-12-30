import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Foundation
import PhraseBankUpdates
import PrestoCVApplication
import PrestoCVCoachFiles
import Testing
import TradeCVs

/// The coach's lines from the signed list of the device, and its refresh (#868, ADR 0048), over the real reader,
/// refresher, disk stores and bundle.
@Suite("The phrase bank the coach reads with the updates on")
struct UpdatedCoachBanksTests {
    private let logger = RecordingLogger()
    private let shipped = BankFixtureFile("cook")
    private let newer = BankFixtureFile("baker")

    /// The adapters over a device, removed at the end.
    private func on(
        bundled: [BankFixtureFile]?,
        _ body: (BankFixtureDevice, UpdatedCoachBanks, CoachBankUpdates) async throws -> Void
    ) async throws {
        let device = try BankFixtureDevice(bundled: bundled)
        defer {
            do { try device.remove() } catch { Issue.record(error) }
        }
        try await body(
            device, UpdatedCoachBanks(reader: device.reader, logger: logger),
            CoachBankUpdates(refresher: device.refresher, logger: logger))
    }

    private func trades(_ banks: UpdatedCoachBanks, _ market: Market = .italy) async -> [String]? {
        await banks.files(of: market)?.flatMap(\.trades).map(\.id)
    }

    @Test("Before any refresh the bundled lines are read, and nothing is asked of the site nor written")
    func bundled() async throws {
        try await on(bundled: [shipped]) { device, banks, _ in
            #expect(await trades(banks) == ["cook"])
            #expect(await trades(banks, .france) == [])
            #expect(device.site.requests.withLock { $0 }.isEmpty)
            #expect(logger.events.isEmpty)
        }
    }

    @Test("A refresh takes the files of its markets alone, and the next reading gives them")
    func refreshed() async throws {
        try await on(bundled: [shipped]) { device, banks, updates in
            let french = BankFixtureFile("boulanger", market: .france)
            device.publish(version: 2, [newer, french])
            await updates.refresh([.italy])
            #expect(await trades(banks) == ["baker"])
            #expect(await trades(banks, .france) == [], "Named and not asked for is neither refused nor damaged")
            #expect(device.site.requests.withLock { $0 } == ["root 2", "manifest", "file \(newer.hash)"])
            #expect(logger.entry("coach.bank.file")?.line
                == "coach.bank.file market=it-IT part=curated outcome=kept")
            #expect(logger.entry("coach.bank.refreshed")?.line
                == "coach.bank.refreshed checked=true hasList=true kept=1")
        }
    }

    @Test("The lines of a CV come from the files of the search, before a refresh and after, each with the list's hash")
    func namedFiles() async throws {
        try await on(bundled: [shipped]) { device, banks, updates in
            #expect(await banks.namedFiles(of: .italy).map(\.hash.hex) == ["\(shipped.hash)"])
            device.publish(version: 2, [newer])
            await updates.refresh([.italy])
            let named = await banks.namedFiles(of: .italy)
            #expect(named.map(\.file) == (await banks.files(of: .italy)))
            #expect(named.map(\.hash.hex) == ["\(newer.hash)"])
            #expect(await banks.namedFiles(of: .france).isEmpty)
        }
    }

    @Test("A second refresh the same day asks the site for nothing")
    func nothingDue() async throws {
        try await on(bundled: [shipped]) { device, _, updates in
            device.publish(version: 2, [newer])
            await updates.refresh([.italy])
            let asked = device.site.requests.withLock { $0.count }
            await updates.refresh([.italy])
            #expect(device.site.requests.withLock { $0.count } == asked)
        }
    }

    @Test("Without a connection the coach goes on with the lines it has")
    func offline() async throws {
        try await on(bundled: [shipped]) { device, banks, updates in
            device.site.isOffline.withLock { $0 = true }
            await updates.refresh([.italy])
            #expect(await trades(banks) == ["cook"])
            #expect(logger.entry("coach.bank.trust")?.line == "coach.bank.trust fault=siteUnreachable")
            #expect(logger.entry("coach.bank.trust")?.level == .info)
        }
    }

    @Test("A manifest another key signed changes no line, asks for no file, and is logged with its check")
    func otherKey() async throws {
        try await on(bundled: [shipped]) { device, banks, updates in
            device.publish(version: 2, [newer], signedBy: Data([0x04] + [UInt8](repeating: 9, count: 64)))
            await updates.refresh([.italy])
            #expect(await trades(banks) == ["cook"])
            #expect(device.site.requests.withLock { $0 } == ["root 2", "manifest"])
            #expect(logger.entry("coach.bank.trust")?.line == "coach.bank.trust fault=manifestRefused check=signature")
        }
    }

    @Test("Bytes the signed list does not name are never read, from the bundle or from the site")
    func bytesNotNamed() async throws {
        try await on(bundled: [shipped]) { device, banks, updates in
            device.publish(version: 2, [newer])
            device.site.files.withLock { $0[newer.hash] = BankFixtureFile("thief").bytes }
            await updates.refresh([.italy])
            #expect(await trades(banks) == [], "The bundled file is no longer named, and the site's is another")
            #expect(logger.entry("coach.bank.file")?.value("outcome") == .token("notReceived"))
        }
    }

    @Test("A signed file that breaks a rule is set aside, and logged with its market, part and check")
    func setAside() async throws {
        try await on(bundled: [shipped]) { device, _, updates in
            device.publish(version: 2, [BankFixtureFile("baker", extra: #","unknown":1"#)])
            await updates.refresh([.italy])
            #expect(logger.entry("coach.bank.file")?.line
                == "coach.bank.file market=it-IT part=curated outcome=setAside check=unreadable")
            #expect(logger.entry("coach.bank.file")?.level == .notice)
        }
    }

    @Test("A download damaged on the disk is not a market with no trade, and the reading that passed over it is logged")
    func passedOver() async throws {
        try await on(bundled: [shipped]) { device, banks, updates in
            device.publish(version: 2, [newer])
            await updates.refresh([.italy])
            let file = device.store.appendingPathComponent("Files/\(newer.hash).json")
            try newer.bytes.dropLast().write(to: file)
            #expect(await trades(banks) == nil)
            #expect(logger.entry("coach.bank.passedOver")?.line
                == "coach.bank.passedOver market=it-IT part=curated check=notReceived")
        }
    }

    @Test("With no list that stands at the device's floor the bank cannot be read, in any market")
    func noList() async throws {
        try await on(bundled: [shipped]) { device, banks, updates in
            device.publish(version: 2, [newer])
            await updates.refresh([.italy])
            try FileManager.default.removeItem(at: device.store)
            #expect(await trades(banks) == nil)
            #expect(await trades(banks, .france) == nil)
        }
    }

    @Test("With no bundled manifest the bank cannot be read, nothing is asked of the site, and the log says why")
    func noManifest() async throws {
        try await on(bundled: nil) { device, banks, updates in
            device.publish(version: 2, [newer])
            await updates.refresh([.italy])
            #expect(await trades(banks) == nil)
            #expect(device.site.requests.withLock { $0 }.isEmpty)
            #expect(logger.entries("coach.bank.noTrust").map(\.line)
                == Array(repeating: "coach.bank.noTrust reason=bundle check=unreadable", count: 2))
        }
    }

    @Test("A refresh that is cancelled ends with nothing asked and nothing logged as a failure")
    func cancelled() async throws {
        try await on(bundled: [shipped]) { device, _, updates in
            device.publish(version: 2, [newer])
            let refresh = Task {
                while !Task.isCancelled { await Task.yield() }
                await updates.refresh([.italy])
            }
            refresh.cancel()
            await refresh.value
            #expect(device.site.requests.withLock { $0 }.isEmpty)
            #expect(logger.events.isEmpty)
        }
    }

    @Test("Erase everything removes the downloaded files and the times, and keeps the signed messages")
    func erase() async throws {
        try await on(bundled: [shipped]) { device, banks, updates in
            device.publish(version: 2, [newer])
            await updates.refresh([.italy])
            let files = device.store.appendingPathComponent("Files").path
            #expect(try FileManager.default.contentsOfDirectory(atPath: files).count == 1)

            #expect(await updates.eraseAll() == EraseAllReport(erased: 0))

            let left = try FileManager.default.subpathsOfDirectory(atPath: device.store.path)
            #expect(!left.contains { $0.contains(newer.hash) || $0.contains("refresh") }, "\(left)")
            #expect(left.contains { $0.hasPrefix("state-") }, "\(left)")
            #expect(await trades(banks) == [], "The withdrawn bundled file does not come back")
        }
    }

    @Test("What an erasure could not remove is told, and logged by its kind",
          .enabled(if: NSUserName() != "root", "root removes anything"),
          arguments: [("Files", "Files", "files"), ("", "refresh.json", "record")])
    func notErased(folder: String, remaining: String, kind: String) async throws {
        try await on(bundled: [shipped]) { device, _, updates in
            device.publish(version: 2, [newer])
            await updates.refresh([.italy])
            let locked = device.store.appendingPathComponent(folder).path
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked)
            let report = await updates.eraseAll()
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked)
            #expect(report == EraseAllReport(erased: 0, remaining: [RemainingItem(kind: .other, name: remaining)]))
            #expect(logger.entries("coach.bank.notErased").map(\.line) == ["coach.bank.notErased of=\(kind)"])
        }
    }
}
