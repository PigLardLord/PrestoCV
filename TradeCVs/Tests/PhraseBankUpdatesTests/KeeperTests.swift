import Foundation
@testable import PhraseBankUpdates
import Synchronization
import Testing

/// What one keeper does over several calls, and what the next launch finds when a write failed.
@Suite("Phrase bank updates - the keeper's calls")
struct KeeperTests {
    let device: Device

    init() throws { device = try Device() }

    private func failStates(_ error: (any Error)?) { device.states.saveFailure.withLock { $0 = error } }
    private func failFloors(_ error: (any Error)?) { device.floors.saveFailure.withLock { $0 = error } }
    private var keptFloor: BankFloor? { device.floors.kept.withLock { $0?.floor } }

    // MARK: Writes that fail

    @Test("A stop that is not saved stays a fault at each refresh, until one saves it")
    func unsavedStop() async throws {
        let keeper = device.keeper
        device.publish(epoch: 1, version: 6, [3])
        _ = try await keeper.refresh()
        device.serveStop(epoch: 2, approved: [1])
        failStates(Broken())
        for _ in 1...2 {
            let report = try await keeper.refresh()
            #expect(report.files == [1])
            #expect(report.faults.contains(.stateNotSaved))
        }
        failStates(nil)
        #expect(try await keeper.refresh().faults.contains(.stateNotSaved) == false)
        let next = try await device.load()
        #expect(next.files == [1])
        #expect(next.faults.isEmpty)
    }

    @Test("After a stop that was not saved the next launch gives no line, and a refresh ends that")
    func nextLaunchAfterUnsavedStop() async throws {
        device.publish(epoch: 1, version: 6, [3])
        try await device.start()
        device.serveStop(epoch: 2, approved: [1])
        failStates(Broken())
        try await device.start()
        #expect(try await device.load().files == nil)
        // Also while the disk still refuses every write.
        #expect(try await device.start().files == [1])
        failStates(nil)
        #expect(try await device.start().files == [1])
        #expect(try await device.load().files == [1])
    }

    @Test("After a manifest that was not saved the next launch gives no line, and a refresh ends that")
    func nextLaunchAfterUnsavedManifest() async throws {
        device.publish(epoch: 1, version: 6, [3])
        failStates(Broken())
        #expect(try await device.start().files == [3])
        #expect(try await device.load().files == nil)
        failStates(nil)
        #expect(try await device.start().files == [3])
        #expect(try await device.load().files == [3])
    }

    @Test("A stop that nothing could keep holds in this process, and is kept as soon as a write succeeds")
    func stopHeldInMemory() async throws {
        let keeper = device.keeper
        _ = try await keeper.load()
        device.serveStop(epoch: 2, approved: [1])
        failStates(Broken())
        failFloors(Broken())
        #expect(try await keeper.refresh().faults == [.stateNotSaved, .floorNotSaved])
        device.site.fail("root 2", Broken())
        device.site.fail("root 3", Broken())
        let offline = try await keeper.refresh()
        #expect(offline.files == [1])
        #expect(offline.faults == [.stateNotSaved, .floorNotSaved, .siteUnreachable])
        failStates(nil)
        failFloors(nil)
        #expect(try await keeper.load().faults.isEmpty)
        #expect(try await device.load().files == [1])
        #expect(keptFloor?.epoch == 2)
    }

    @Test("A stop whose write was cancelled still holds at the next call")
    func cancelledWrite() async throws {
        let keeper = device.keeper
        device.serveStop(epoch: 2, approved: [1])
        failStates(CancellationError())
        await #expect(throws: CancellationError.self) { try await keeper.refresh() }
        failStates(nil)
        #expect(try await keeper.load().files == [1])
        #expect(try await device.load().files == [1])
    }

    @Test("A stop whose floor was not written still holds when its state cannot be read at the next call")
    func stopWithoutItsFloor() async throws {
        for failure in [Broken(), CancellationError()] as [any Error] {
            let device = try Device()
            let keeper = device.keeper
            _ = try await keeper.load()
            device.serveStop(epoch: 2, approved: [1])
            device.floors.saveFailure.withLock { $0 = failure }
            _ = try? await keeper.refresh()
            #expect(device.states.copies.withLock { $0.count } == 1)
            device.states.failure.withLock { $0 = Broken() }
            device.floors.saveFailure.withLock { $0 = Broken() }
            for _ in 1...2 {
                let report = try await keeper.load()
                #expect(report.files == [1])
                #expect(report.faults.contains(.floorNotSaved))
            }
        }
    }

    @Test("A stop whose floor alone was written keeps its files in this process, until its state is written too")
    func stopWithoutItsState() async throws {
        let keeper = device.keeper
        device.serveStop(epoch: 2, approved: [1])
        failStates(Broken())
        _ = try await keeper.refresh()
        #expect(keptFloor?.epoch == 2)
        let held = try await keeper.load()
        #expect(held.files == [1])
        #expect(held.faults == [.stateNotSaved])
        failStates(nil)
        #expect(try await keeper.load().faults.isEmpty)
        #expect(try await device.load().files == [1])
    }

    @Test("A state found by a load holds until its floor is written")
    func loadedWithoutItsFloor() async throws {
        device.serveStop(epoch: 2, approved: [1])
        failFloors(Broken())
        try await device.start()
        let keeper = device.keeper
        #expect(try await keeper.load().files == [1])
        device.loseState()
        #expect(try await keeper.load().files == [1])
        failFloors(nil)
        #expect(try await keeper.load().faults.isEmpty)
        #expect(try await device.load().files == [1])
    }

    @Test("The bundle, held for its floor, is never written over a state that cannot be read")
    func bundleHeld() async throws {
        device.publish(epoch: 1, version: 6, [3])
        failFloors(Broken())
        try await device.start()
        device.states.failure.withLock { $0 = Broken() }
        let keeper = device.keeper
        for _ in 1...3 { #expect(try await keeper.load().files == [1, 2]) }
        device.states.failure.withLock { $0 = nil }
        #expect(device.states.attempts.withLock { $0.count } == 1)
        #expect(try await keeper.load().files == [3])
    }

    @Test("A floor that is not saved is a fault at each call, until one saves it")
    func unsavedFloor() async throws {
        let keeper = device.keeper
        device.publish(epoch: 1, version: 6, [3])
        failFloors(Broken())
        #expect(try await keeper.refresh().faults == [.floorNotSaved])
        #expect(try await keeper.load().faults == [.floorNotSaved])
        failFloors(nil)
        #expect(try await keeper.load().faults.isEmpty)
        #expect(keptFloor?.version == 6)
    }

    @Test("A state that was not saved gives way to a newer one in the store")
    func unsavedAndOlder() async throws {
        let keeper = device.keeper
        device.publish(epoch: 1, version: 6, [3])
        failStates(Broken())
        _ = try await keeper.refresh()
        failStates(nil)
        device.publish(epoch: 1, version: 10, [4])
        try await device.start()
        #expect(try await keeper.load().files == [4])
        #expect(try await device.load().files == [4])
    }

    @Test("A stop below the floor pushes no good copy out of the store")
    func stopBelowTheFloor() async throws {
        device.serveStop(epoch: 2, approved: [1])
        device.serveKey(epoch: 3)
        device.publish(epoch: 3, version: 4, [7])
        try await device.start()
        device.site.state.withLock { $0.roots[3] = nil }
        device.states.failure.withLock { $0 = Broken() }
        let keeper = device.keeper
        // Twice, since the store has two copies.
        for _ in 1...2 { #expect(try await keeper.refresh().files == nil) }
        device.states.failure.withLock { $0 = nil }
        #expect(try await keeper.load().files == [7])
    }

    // MARK: Several calls

    @Test("An older manifest, replayed to the same keeper, is refused and the floor stays")
    func replay() async throws {
        let keeper = device.keeper
        _ = try await keeper.load()
        device.publish(epoch: 1, version: 10, [3])
        _ = try await keeper.refresh()
        device.publish(epoch: 1, version: 6, [4])
        let report = try await keeper.refresh()
        #expect(report.files == [3])
        #expect(report.faults == [.manifestRefused(.belowFloor)])
        #expect(keptFloor?.version == 10)
    }

    /// A refresh that holds the site's answer, a manifest of version 6, and the gate that lets it go on.
    private func heldRefresh(of keeper: BankTrustKeeper) async -> (Task<BankTrustReport, any Error>, Gate) {
        let gate = Gate()
        device.site.gate.withLock { $0 = gate }
        device.publish(epoch: 1, version: 6, [4])
        let refresh = Task { try await keeper.refresh() }
        await gate.arrived()
        return (refresh, gate)
    }

    @Test("Of two refreshes that overlap, the second starts when the first has ended, and the floor never goes down")
    func overlap() async throws {
        let keeper = device.keeper
        let (first, gate) = await heldRefresh(of: keeper)
        device.publish(epoch: 1, version: 10, [3])
        let second = Task { try await keeper.refresh() }
        while await keeper.openings.count < 2 { await Task.yield() }
        #expect(device.site.requests == ["root 2", "manifest"])
        await gate.open()
        #expect(try await first.value.files == [4])
        #expect(try await second.value.files == [3])
        #expect(device.site.requests == ["root 2", "manifest", "root 2", "manifest"])
        #expect(device.floors.saved.withLock { $0.map(\.floor.version) } == [5, 6, 10])
    }

    @Test("A load during a refresh answers at once with what the keeper has verified")
    func loadDuringRefresh() async throws {
        let keeper = device.keeper
        let (refresh, gate) = await heldRefresh(of: keeper)
        // Were the load to wait for the refresh, this would end both, and the load would answer [4].
        let hangGuard = Task {
            try await Task.sleep(for: .seconds(20))
            await gate.open()
        }
        #expect(try await keeper.load().files == [1, 2])
        hangGuard.cancel()
        await gate.open()
        #expect(try await refresh.value.files == [4])
        #expect(try await keeper.load().files == [4])
    }

    @Test("A load behind the first refresh waits for its load step, never for the site")
    func loadBehindFirstRefresh() async throws {
        let baseline = Gate()
        var device = device
        device.baselineGate = baseline
        let keeper = device.keeper
        let gate = Gate()
        device.site.gate.withLock { $0 = gate }
        device.publish(epoch: 1, version: 6, [4])
        let refresh = Task { try await keeper.refresh() }
        await baseline.arrived()
        let load = Task { try await keeper.load() }
        await baseline.open()
        // Were the load to wait for the site, this would let it end, with [4].
        let hangGuard = Task {
            try await Task.sleep(for: .seconds(3))
            await gate.open()
        }
        #expect(try await load.value.files == [1, 2])
        hangGuard.cancel()
        await gate.open()
        #expect(try await refresh.value.files == [4])
    }

    @Test("A load behind a refresh cancelled before its load step does that step itself")
    func loadBehindCancelledRefresh() async throws {
        let baseline = Gate()
        var device = device
        device.baselineGate = baseline
        let keeper = device.keeper
        let first = Task { try await keeper.load() }
        await baseline.arrived()
        let refresh = Task { try await keeper.refresh() }
        while await keeper.openings.count < 1 { await Task.yield() }
        refresh.cancel()
        let load = Task { try await keeper.load() }
        await baseline.open()
        await #expect(throws: CancellationError.self) { try await refresh.value }
        #expect(try await first.value.files == [1, 2])
        #expect(try await load.value.files == [1, 2])
        #expect(device.site.requests.isEmpty)
    }

    @Test("A load that waited for a failed first refresh waits for the load step of the next one, never for the site")
    func loadBehindFailedRefresh() async throws {
        let baseline = Gate()
        var device = device
        device.baselineGate = baseline
        device.baselineFailures = 1
        let keeper = device.keeper
        let first = Task { try await keeper.refresh() }
        await baseline.arrived()
        // Each runs at once up to the keeper, which takes them in this order: the second refresh comes when the load
        // already waits for the first.
        let load = Task.immediate { try await keeper.load() }
        let gate = Gate()
        device.site.gate.withLock { $0 = gate }
        device.publish(epoch: 1, version: 6, [4])
        let second = Task.immediate { try await keeper.refresh() }
        while await keeper.openings.count < 2 { await Task.yield() }
        await baseline.open()
        // Were the load to wait for the second refresh, this would end both, and the load would answer [4].
        let hangGuard = Task {
            try await Task.sleep(for: .seconds(3))
            await gate.open()
        }
        let answer = try await load.value.files
        #expect(answer == [1, 2])
        hangGuard.cancel()
        await gate.open()
        await #expect(throws: BankTrustError.bundle(nil)) { try await first.value }
        #expect(try await second.value.files == [4])
    }

    @Test("A refresh cancelled while it waits its turn asks the site for nothing")
    func cancelledWaiting() async throws {
        let keeper = device.keeper
        let (first, gate) = await heldRefresh(of: keeper)
        let second = Task { try await keeper.refresh() }
        while await keeper.openings.count < 2 { await Task.yield() }
        second.cancel()
        await gate.open()
        await #expect(throws: CancellationError.self) { try await second.value }
        #expect(try await first.value.files == [4])
        #expect(device.site.requests == ["root 2", "manifest"])
    }
}
