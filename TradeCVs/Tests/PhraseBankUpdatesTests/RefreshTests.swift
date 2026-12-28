import Foundation
@testable import PhraseBankUpdates
import Synchronization
import Testing
import TradeCVs

private let check = ["root 2", "manifest"]
private let day: TimeInterval = 24 * 60 * 60
private let hour: TimeInterval = 60 * 60

/// When the site is checked, which files are taken, and what a failure leaves (ADR 0048, section 5).
@Suite("Phrase bank updates - the refresh")
struct RefreshTests {
    var device: Device
    let bundled = ServedFile("Inclusa")
    let curated = ServedFile("Scritta", revision: 2)
    let open = ServedFile("Pubblica", part: .open)

    init() throws {
        device = try Device()
        device.bundle(bundled)
    }

    /// The coach started by a new launch of the app: only the stores remember anything.
    @discardableResult
    private func start(_ markets: Market...) async throws -> BankRefreshReport {
        try await device.refresher(device.keeper).refresh(markets: markets.isEmpty ? [.italy] : markets)
    }

    /// The files another launch reads.
    private func read(_ market: Market = .italy) async throws -> [BankHash] {
        try await device.reader(device.keeper).bank(of: market).files.map(\.entry.hash)
    }

    private var stored: Set<BankHash> { device.files.held.withLock { Set($0.keys) } }
    private var record: BankRefreshRecord? { device.records.kept.withLock { $0 } }

    // MARK: When the site is checked

    @Test("The first start checks the site and takes the newest file of each part of its market, and no other")
    func firstStart() async throws {
        device.publish(version: 6, curated, bundled, open, ServedFile("Deutsch", market: .germany))
        let report = try await start()
        #expect(device.site.requests == check + [curated.request, open.request])
        #expect(report.didCheck)
        #expect(report.files.map(\.outcome) == [.kept, .kept])
        #expect(report.faults.isEmpty && report.trust.faults.isEmpty)
        #expect(try await read() == [curated.hash, open.hash])
    }

    @Test("Each market is taken once, in the order given")
    func markets() async throws {
        let german = ServedFile("Deutsch", market: .germany)
        device.publish(version: 6, curated, german)
        try await start(.germany, .italy, .germany)
        #expect(device.site.requests == check + [german.request, curated.request])
    }

    @Test("A successful check holds for a day: until then only a file the device lacks is asked for")
    func withinADay() async throws {
        device.publish(version: 6, curated, open)
        try await start()
        _ = device.site.takeRequests()
        device.clock.advance(day)
        let report = try await start()
        #expect(device.site.takeRequests().isEmpty)
        #expect(!report.didCheck && report.files.isEmpty)
        device.files.held.withLock { $0[open.hash] = nil }
        try await start()
        #expect(device.site.takeRequests() == [open.request])
        device.clock.advance(1)
        try await start()
        #expect(device.site.takeRequests() == check)
    }

    @Test("A failed check holds for an hour, and is none of the successful ones")
    func withinAnHour() async throws {
        device.site.fail("manifest", Broken())
        try await start()
        #expect(record?.lastCheck == device.clock.now())
        #expect(record?.lastSuccess == nil)
        _ = device.site.takeRequests()
        device.clock.advance(hour - 1)
        try await start()
        #expect(device.site.takeRequests().isEmpty)
        device.clock.advance(1)
        try await start()
        #expect(device.site.takeRequests() == check)
    }

    @Test("Only a check that took everything is a successful one", arguments: UnsuccessfulCheck.allCases)
    func unsuccessful(_ kind: UnsuccessfulCheck) async throws {
        device.publish(version: 6, curated)
        switch kind {
        case .manifestMissing: device.site.serve(manifest: nil)
        case .manifestRefused: device.site.serve(manifest: Data("{}".utf8))
        case .rootMessageRefused: device.site.serve(root: 2, Data("{}".utf8))
        case .stateNotSaved: device.states.saveFailure.withLock { $0 = Broken() }
        case .floorNotSaved: device.floors.saveFailure.withLock { $0 = Broken() }
        }
        try await start()
        #expect(record?.lastCheck == device.clock.now())
        #expect(record?.lastSuccess == nil)
    }

    @Test("A stored time later than the clock's makes the check due", arguments: [true, false])
    func laterTime(failed: Bool) async throws {
        device.publish(version: 6, curated)
        if failed { device.site.fail("manifest", Broken()) }
        try await start()
        #expect((record?.lastSuccess == nil) == failed)
        _ = device.site.takeRequests()
        device.clock.advance(-10)
        try await start()
        #expect(device.site.takeRequests() == check)
        // The time is replaced, so the limits hold again, also after a failure.
        device.site.fail("manifest", Broken())
        device.clock.advance(-10)
        try await start()
        _ = device.site.takeRequests()
        try await start()
        #expect(device.site.takeRequests().isEmpty)
    }

    @Test("With no list the site is checked at every start, whatever the times say, and the files stay")
    func noList() async throws {
        device.publish(version: 6, curated)
        try await start()
        device.loseState()
        device.site.fail("root 2", Broken())
        for _ in 1...2 {
            _ = device.site.takeRequests()
            let report = try await start()
            #expect(report.trust.trust.list == nil)
            #expect(device.site.takeRequests() == ["root 2"])
        }
        #expect(stored == [curated.hash])
        device.site.state.withLock { $0.failures = [:] }
        try await start()
        #expect(device.site.requests == check)
        #expect(try await read() == [curated.hash])
    }

    @Test("A file the site does not have brings one check in that start, and the new list's file is taken")
    func missingFile() async throws {
        device.publish(version: 6, curated, bundled)
        device.site.state.withLock { $0.files = [:] }
        // The check was just made, so there is no other.
        #expect(try await start().files.map(\.outcome) == [.missing])
        #expect(device.site.takeRequests() == check + [curated.request])
        let report = try await start()
        #expect(report.didCheck)
        #expect(report.files.map(\.outcome) == [.missing])
        #expect(device.site.takeRequests() == [curated.request] + check)
        let next = ServedFile("Successiva", revision: 3)
        device.publish(version: 7, next, bundled)
        #expect(try await start().files.map(\.outcome) == [.missing, .kept])
        #expect(device.site.takeRequests() == [curated.request] + check + [next.request])
        #expect(try await read() == [next.hash])
    }

    @Test("After the check that a missing file brings, no file is asked for twice")
    func askedOnce() async throws {
        device.publish(version: 6, curated, bundled)
        device.site.state.withLock { $0.files = [:] }
        try await start()
        _ = device.site.takeRequests()
        device.publish(version: 7, curated, bundled, open)
        device.site.state.withLock { $0.files[curated.hash] = nil }
        #expect(try await start().files.map(\.outcome) == [.missing, .kept])
        #expect(device.site.requests == [curated.request] + check + [open.request])
    }

    // MARK: Which files are taken

    @Test("While the newest file does not come, no older one is asked for")
    func newestAlone() async throws {
        let older = ServedFile("Prima", revision: 1)
        device.publish(version: 6, curated, older)
        device.site.state.withLock { $0.files[curated.hash] = nil }
        try await start()
        #expect(device.site.requests == check + [curated.request])
        #expect(stored.isEmpty)
    }

    @Test("A file that fails loses neither the others nor the ones already there", arguments: FailedFile.allCases)
    func oneFails(_ kind: FailedFile) async throws {
        device.publish(version: 6, curated, open)
        try await start()
        let newer = ServedFile("Nuova", revision: 3), newerOpen = ServedFile("Altra", revision: 2, part: .open)
        device.publish(version: 7, newer, curated, newerOpen, open)
        let whole = newer.bytes
        switch kind {
        case .unreachable: device.site.fail(newer.request, Broken())
        case .missing: device.site.state.withLock { $0.files[newer.hash] = nil }
        case .cutShort: device.site.state.withLock { $0.files[newer.hash] = whole.dropLast() }
        case .longer: device.site.state.withLock { $0.files[newer.hash] = whole + [0x20] }
        case .changed: device.site.state.withLock { $0.files[newer.hash] = Data(whole.reversed()) }
        case .notSaved: device.files.saveFailures.withLock { $0[newer.hash] = Broken() }
        }
        device.clock.advance(day + 1)
        #expect(try await start().files.map(\.outcome) == [kind.outcome, .kept])
        #expect(stored == [curated.hash, newerOpen.hash])
        #expect(try await read() == [curated.hash, newerOpen.hash])
        // It is asked for again at the next start, and then takes the place of the older one.
        device.site.state.withLock { $0.failures = [:] }
        device.site.serve(newer)
        device.files.saveFailures.withLock { $0 = [:] }
        _ = device.site.takeRequests()
        #expect(try await start().files.map(\.outcome) == [.kept])
        #expect(device.site.takeRequests() == [newer.request])
        #expect(stored == [newer.hash, newerOpen.hash])
        #expect(try await read() == [newer.hash, newerOpen.hash])
    }

    @Test("A file that breaks a rule is set aside for this build, and the next one is taken in its place")
    mutating func setAside() async throws {
        let broken = ServedFile("Vedi www.example.com", revision: 3)
        device.publish(version: 6, broken, curated)
        let report = try await start()
        #expect(report.files.map(\.entry.hash) == [broken.hash, curated.hash])
        guard case .setAside(.unreadable) = report.files.first?.outcome else {
            Issue.record("the outcome is \(String(describing: report.files.first))")
            return
        }
        #expect(stored == [curated.hash])
        #expect(record?.setAside == [broken.hash: 7])
        _ = device.site.takeRequests()
        #expect(try await start().files.isEmpty)
        #expect(device.site.takeRequests().isEmpty)
        // Another build may read it.
        device.build = 8
        try await start()
        #expect(device.site.takeRequests() == [broken.request])
        #expect(record?.setAside == [broken.hash: 8])
    }

    @Test("A file on the device that this build refuses is set aside, and leaves the disk")
    func heldAndRefused() async throws {
        let broken = ServedFile("Vedi www.example.com", revision: 3)
        device.publish(version: 6, broken, curated)
        device.files.put(broken)
        try await start()
        #expect(device.site.requests == check + [curated.request])
        #expect(stored == [curated.hash])
        #expect(record?.setAside == [broken.hash: 7])
    }

    @Test("What another build set aside is forgotten at the next check")
    func setAsideByAnotherBuild() async throws {
        let german = ServedFile("Deutsch", market: .germany)
        device.publish(version: 6, curated, german)
        let earlier = BankRefreshRecord(lastCheck: nil, lastSuccess: nil, setAside: [german.hash: 6])
        device.records.kept.withLock { $0 = earlier }
        try await start()
        #expect(record?.setAside.isEmpty == true)
    }

    @Test("A file set aside is forgotten once no list names it")
    func setAsideForgotten() async throws {
        device.publish(version: 6, ServedFile("Vedi www.example.com", revision: 3), curated)
        try await start()
        #expect(record?.setAside.count == 1)
        device.publish(version: 7, curated)
        device.clock.advance(day + 1)
        try await start()
        #expect(record?.setAside.isEmpty == true)
    }

    @Test("A file for a newer build is kept for it, beside the next one, which this build reads")
    mutating func newerBuild() async throws {
        let later = ServedFile("Futura", revision: 3, build: 8)
        device.publish(version: 6, later, curated)
        #expect(try await start().files.map(\.outcome) == [.waiting, .kept])
        #expect(stored == [later.hash, curated.hash])
        #expect(try await read() == [curated.hash])
        _ = device.site.takeRequests()
        device.build = 8
        #expect(try await start().files.isEmpty)
        #expect(device.site.takeRequests().isEmpty)
        #expect(stored == [later.hash])
        #expect(try await read() == [later.hash])
    }

    @Test("What the new list does not name is removed; a named file of another market stays")
    func withdrawn() async throws {
        let german = ServedFile("Deutsch", market: .germany)
        let dropped = ServedFile("Vecchio", market: .germany, part: .open)
        device.publish(version: 6, curated, german, dropped, open)
        try await start(.italy, .germany)
        device.publish(version: 7, curated, german)
        device.clock.advance(day + 1)
        try await start()
        #expect(stored == [curated.hash, german.hash])
        #expect(try await read(.germany) == [german.hash])
    }

    @Test("A bundled file is never asked for, and a download of it is removed")
    mutating func bundledFile() async throws {
        device.publish(version: 6, curated, open)
        try await start()
        device.bundle(version: 6, curated, open)
        _ = device.site.takeRequests()
        try await start()
        #expect(device.site.takeRequests().isEmpty)
        #expect(stored.isEmpty)
        #expect(try await read() == [curated.hash, open.hash])
    }

    @Test("A file damaged on the disk is asked for again")
    func damaged() async throws {
        device.publish(version: 6, curated)
        try await start()
        device.files.held.withLock { $0[curated.hash] = curated.bytes.dropLast() }
        #expect(try await start().files.map(\.outcome) == [.kept])
        #expect(try await read() == [curated.hash])
    }

    // MARK: No network, a full disk

    @Test("With no network nothing changes and the lines the device has stay")
    func offline() async throws {
        device.publish(version: 6, curated)
        try await start()
        device.clock.advance(day + 1)
        for request in check { device.site.fail(request, Broken()) }
        let report = try await start()
        #expect(report.trust.faults == [.siteUnreachable])
        #expect(try await read() == [curated.hash])
    }

    @Test("A full disk loses nothing that is there, and the start after it has room takes the rest")
    func fullDisk() async throws {
        device.publish(version: 6, curated)
        try await start()
        let newer = ServedFile("Nuova", revision: 3)
        device.publish(version: 7, newer, curated)
        device.clock.advance(day + 1)
        device.states.saveFailure.withLock { $0 = Broken() }
        device.records.saveFailure.withLock { $0 = Broken() }
        device.files.saveFailures.withLock { $0[newer.hash] = Broken() }
        let report = try await start()
        #expect(report.trust.faults == [.stateNotSaved])
        #expect(report.files.map(\.outcome) == [.notSaved])
        #expect(report.faults == [.recordNotSaved])
        #expect(stored == [curated.hash])
        // The floor was raised, so the next launch gives no line until it reads the site, which it does at once.
        #expect(try await read().isEmpty)
        device.states.saveFailure.withLock { $0 = nil }
        device.records.saveFailure.withLock { $0 = nil }
        device.files.saveFailures.withLock { $0 = [:] }
        #expect(try await start().files.map(\.outcome) == [.kept])
        #expect(try await read() == [newer.hash])
    }

    @Test("While neither the state nor the floor is written, the files of the list on the disk stay")
    func unsavedList() async throws {
        device.publish(version: 6, curated)
        try await start()
        let newer = ServedFile("Nuova", revision: 3)
        device.publish(version: 7, newer)
        device.clock.advance(day + 1)
        device.states.saveFailure.withLock { $0 = Broken() }
        device.floors.saveFailure.withLock { $0 = Broken() }
        try await start()
        #expect(try await read() == [curated.hash])
    }

    @Test("Once the floor is written the files of the list before it are removed, also when the state is not")
    func unsavedState() async throws {
        device.publish(version: 6, curated)
        try await start()
        device.publish(version: 7, ServedFile("Nuova", revision: 3))
        device.clock.advance(day + 1)
        device.states.saveFailure.withLock { $0 = Broken() }
        try await start()
        #expect(!stored.contains(curated.hash))
    }

    @Test("Files that cannot be removed are a fault, and the next start removes them")
    func notRemoved() async throws {
        device.publish(version: 6, curated)
        try await start()
        let newer = ServedFile("Nuova", revision: 3)
        device.publish(version: 7, newer)
        device.clock.advance(day + 1)
        device.files.removeFailure.withLock { $0 = Broken() }
        #expect(try await start().faults == [.filesNotRemoved])
        #expect(try await read() == [newer.hash])
        device.files.removeFailure.withLock { $0 = nil }
        #expect(try await start().faults.isEmpty)
        #expect(stored == [newer.hash])
    }

    @Test("A record that is not saved still holds in this process, which saves it as soon as it can")
    func recordNotSaved() async throws {
        device.publish(version: 6, curated)
        let refresher = device.refresher(device.keeper)
        device.records.saveFailure.withLock { $0 = Broken() }
        #expect(try await refresher.refresh(markets: [.italy]).faults == [.recordNotSaved])
        _ = device.site.takeRequests()
        #expect(try await refresher.refresh(markets: [.italy]).faults == [.recordNotSaved])
        #expect(device.site.requests.isEmpty)
        device.records.saveFailure.withLock { $0 = nil }
        #expect(try await refresher.refresh(markets: [.italy]).faults.isEmpty)
        #expect(record?.lastSuccess == device.clock.now())
    }

    @Test("A record that does not read costs a check, and is replaced")
    func recordUnreadable() async throws {
        device.publish(version: 6, curated)
        try await start()
        _ = device.site.takeRequests()
        device.records.failure.withLock { $0 = Broken() }
        #expect(try await start().faults == [.recordUnreadable])
        #expect(device.site.requests == check)
        #expect(record?.lastSuccess == device.clock.now())
    }

    @Test("Without a trust state the refresh throws and asks for nothing")
    mutating func noTrust() async throws {
        device.bundle = nil
        await #expect(throws: BankTrustError.bundle(nil)) { try await start() }
        #expect(device.site.requests.isEmpty)
    }

    // MARK: A process that ends halfway

    @Test("A process ended before any of its writes leaves lines to read, and the next start completes the bank")
    func endedBetweenWrites() async throws {
        var writes = 0, ended = true
        while ended {
            let device = try Device()
            let first = ServedFile("Prima"), firstOpen = ServedFile("Pubblica", part: .open)
            device.publish(version: 6, first, firstOpen)
            _ = try await device.refresher(device.keeper).refresh(markets: [.italy])
            let broken = ServedFile("Vedi www.example.com", revision: 3), next = ServedFile("Seconda", revision: 2)
            let nextOpen = ServedFile("Altra", revision: 2, part: .open)
            device.publish(version: 7, broken, next, first, nextOpen, firstOpen)
            device.clock.advance(day + 1)
            device.lifetime.left.withLock { $0 = writes }
            do {
                _ = try await device.refresher(device.keeper).refresh(markets: [.italy])
                ended = false
            } catch is CancellationError {}
            // What a launch with no network finds.
            device.lifetime.left.withLock { $0 = nil }
            let bank = try await device.reader(device.keeper).bank(of: .italy)
            #expect(bank.files.count == 2, "ended before write \(writes)")
            #expect(bank.refused.isEmpty)
            _ = try await device.refresher(device.keeper).refresh(markets: [.italy])
            let held = device.files.held.withLock { Set($0.keys) }
            #expect(held == [next.hash, nextOpen.hash], "ended before write \(writes)")
            #expect(device.records.kept.withLock { $0?.setAside } == [broken.hash: 7])
            writes += 1
        }
        // The state, the floor, the times, the file set aside, two files and the older ones' removal at least.
        #expect(writes > 7)
    }

    @Test("A refresh cancelled while a file comes keeps none of it, and the files before", arguments: [true, false])
    func cancelled(answers: Bool) async throws {
        device.publish(version: 6, open, curated)
        try await start()
        let newer = ServedFile("Nuova", revision: 3)
        device.publish(version: 7, newer, curated, open)
        device.clock.advance(day + 1)
        let gate = Gate()
        device.site.fileGate.withLock { $0 = gate }
        // A site may tell the end of its task as an error of its own.
        if !answers { device.site.failsOnceHeld.withLock { $0 = Broken() } }
        let refresher = device.refresher(device.keeper)
        let refresh = Task { try await refresher.refresh(markets: [.italy]) }
        await gate.arrived()
        refresh.cancel()
        await gate.open()
        await #expect(throws: CancellationError.self) { try await refresh.value }
        device.site.failsOnceHeld.withLock { $0 = nil }
        #expect(stored == [curated.hash, open.hash])
        #expect(try await read() == [curated.hash, open.hash])
        _ = device.site.takeRequests()
        try await start()
        #expect(device.site.takeRequests() == [newer.request])
    }

    @Test("A check cancelled halfway leaves no time, whatever the site answers", arguments: [true, false])
    func cancelledCheck(answers: Bool) async throws {
        if !answers { device.site.failsOnceHeld.withLock { $0 = Broken() } }
        let gate = Gate()
        device.site.gate.withLock { $0 = gate }
        let refresher = device.refresher(device.keeper)
        let refresh = Task { try await refresher.refresh(markets: [.italy]) }
        await gate.arrived()
        refresh.cancel()
        await gate.open()
        await #expect(throws: CancellationError.self) { try await refresh.value }
        #expect(record?.lastCheck == nil)
    }

    @Test("Of two refreshes that overlap the second starts when the first has ended, and finds nothing to do")
    func overlap() async throws {
        device.publish(version: 6, curated)
        let gate = Gate()
        device.site.fileGate.withLock { $0 = gate }
        let refresher = device.refresher(device.keeper)
        let first = Task { try await refresher.refresh(markets: [.italy]) }
        await gate.arrived()
        let second = Task { try await refresher.refresh(markets: [.italy]) }
        while await refresher.turns.count < 2 { await Task.yield() }
        // Were it not to wait, the second would ask for the file now: nothing holds it.
        await yields { device.site.requests.count > 3 }
        #expect(device.site.requests == check + [curated.request])
        await gate.open()
        #expect(try await first.value.files.map(\.outcome) == [.kept])
        #expect(try await second.value.files.isEmpty)
        #expect(device.site.requests == check + [curated.request])
    }

    // MARK: Erasing

    @Test("Erasing removes the files, the hashes set aside and the times; the state and the floor stay")
    func erase() async throws {
        device.publish(version: 6, ServedFile("Vedi www.example.com", revision: 3), curated)
        let refresher = device.refresher(device.keeper)
        _ = try await refresher.refresh(markets: [.italy])
        let floor = device.floors.kept.withLock { $0 }, states = device.states.copies.withLock { $0 }
        #expect(await refresher.erase().isEmpty)
        #expect(stored.isEmpty)
        #expect(record == nil)
        #expect(device.floors.kept.withLock { $0 } == floor)
        #expect(device.states.copies.withLock { $0 } == states)
        // An older manifest is still refused, and the process remembers nothing of the times either.
        device.publish(version: 5, bundled)
        _ = device.site.takeRequests()
        let report = try await refresher.refresh(markets: [.italy])
        #expect(report.trust.faults == [.manifestRefused(.belowFloor)])
        #expect(device.site.requests.prefix(2) == check[...])
    }

    @Test("Erasing during a refresh ends it first, so that nothing it was taking comes back")
    func eraseDuringRefresh() async throws {
        device.publish(version: 6, curated)
        let gate = Gate()
        device.site.fileGate.withLock { $0 = gate }
        let refresher = device.refresher(device.keeper)
        let refresh = Task { try await refresher.refresh(markets: [.italy]) }
        await gate.arrived()
        let erasure = Task.immediate { await refresher.erase() }
        await yields { await refresher.turns.values.allSatisfy(\.isCancelled) }
        await gate.open()
        await #expect(throws: CancellationError.self) { try await refresh.value }
        #expect(await erasure.value.isEmpty)
        #expect(stored.isEmpty)
        #expect(record == nil)
    }

    @Test("Erasing waits for a file that is being written, and removes it too")
    func eraseDuringWrite() async throws {
        device.publish(version: 6, curated)
        let gate = Gate(), ended = Mutex(false)
        device.files.saveGate.withLock { $0 = gate }
        let refresher = device.refresher(device.keeper)
        let refresh = Task { try await refresher.refresh(markets: [.italy]) }
        await gate.arrived()
        async let left = {
            let left = await refresher.erase()
            ended.withLock { $0 = true }
            return left
        }()
        // Were it not to wait, it would end now, and the file would come after it.
        await yields { ended.withLock { $0 } }
        await gate.open()
        _ = await refresh.result
        #expect(await left.isEmpty)
        #expect(stored.isEmpty)
        #expect(record == nil)
    }

    @Test("What an erasure could not remove is told, and the rest is removed")
    func eraseFails() async throws {
        device.publish(version: 6, curated)
        let refresher = device.refresher(device.keeper)
        _ = try await refresher.refresh(markets: [.italy])
        device.files.removeFailure.withLock { $0 = Broken() }
        #expect(await refresher.erase() == [.files])
        #expect(record == nil)
        device.files.removeFailure.withLock { $0 = nil }
        device.records.saveFailure.withLock { $0 = Broken() }
        #expect(await refresher.erase() == [.record])
        #expect(stored.isEmpty)
    }
}

/// Lets the other tasks run until the condition holds. It gives up after many turns, so that a test whose condition
/// never comes goes on to its expectations, and does not hang.
private func yields(until condition: () async -> Bool) async {
    for _ in 1...20_000 {
        if await condition() { return }
        await Task.yield()
    }
}

/// A check of the site that is not a successful one.
enum UnsuccessfulCheck: CaseIterable {
    case manifestMissing, manifestRefused, rootMessageRefused, stateNotSaved, floorNotSaved
}

/// A file the device does not get, and why.
enum FailedFile: CaseIterable {
    case unreachable, missing, cutShort, longer, changed, notSaved

    var outcome: BankFileOutcome {
        switch self {
        case .unreachable: .unreachable
        case .missing: .missing
        case .cutShort, .longer, .changed: .notReceived
        case .notSaved: .notSaved
        }
    }
}
