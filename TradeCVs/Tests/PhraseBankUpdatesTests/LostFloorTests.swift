import Foundation
@testable import PhraseBankUpdates
import Synchronization
import Testing

/// Row 7, for a floor that is there and does not read: what a device does until the site gives it a manifest.
@Suite("Phrase bank updates - a floor that does not read")
struct LostFloorTests {
    let device: Device

    init() throws { device = try Device() }

    private func damageFloor() { device.floors.isDamaged.withLock { $0 = true } }
    private var isDamaged: Bool { device.floors.isDamaged.withLock { $0 } }
    private var keptFloor: BankFloor? { device.floors.kept.withLock { $0?.floor } }

    /// Takes these versions of epoch 1, each naming the file of its number, and then loses the floor.
    private func take(_ versions: Int...) async throws {
        for version in versions {
            device.publish(epoch: 1, version: version, [version])
            try await device.start()
        }
        damageFloor()
    }

    @Test("There is no line, and no floor is written, until a check takes a manifest: the same one is enough")
    func waitsForTheSite() async throws {
        try await take(6)
        device.site.fail("root 2", Broken())
        let loaded = try await device.load(), offline = try await device.start()
        #expect(loaded.files == nil)
        #expect(loaded.faults == [.floorDamaged])
        #expect(offline.files == nil)
        #expect(offline.faults == [.floorDamaged, .siteUnreachable])
        #expect(isDamaged)

        device.site.state.withLock { $0.failures = [:] }
        let healed = try await device.start()
        #expect(healed.files == [6])
        #expect(healed.faults == [.floorDamaged])
        #expect(healed.isSuccessfulCheck)
        #expect(!isDamaged)
        #expect(keptFloor == healed.trust.floor)
        let next = try await device.load()
        #expect(next.files == [6])
        #expect(next.faults.isEmpty)
    }

    @Test("The newest state that verifies is the least the site may give: nothing below it, nor another in its place")
    func notBelowTheState() async throws {
        try await take(6, 7)
        for (version, file) in [(5, 5), (6, 6), (7, 8)] {
            device.publish(epoch: 1, version: version, [file])
            let report = try await device.start()
            #expect(report.files == nil)
            #expect(report.faults == [.floorDamaged, .manifestRefused(.belowFloor)])
            #expect(isDamaged)
        }
        device.publish(epoch: 1, version: 8, [8])
        #expect(try await device.start().files == [8])
        #expect(keptFloor?.version == 8)
    }

    @Test("With the state lost too the bundle is the least the site may give, as on a fresh install")
    func notBelowTheBundle() async throws {
        try await take(6)
        device.loseState()
        #expect(try await device.load().files == nil)
        device.publish(epoch: 1, version: 4, [4])
        #expect(try await device.start().faults == [.floorDamaged, .manifestRefused(.belowFloor)])
        device.publish(epoch: 1, version: 7, [7])
        #expect(try await device.start().files == [7])
    }

    @Test("A stop is kept at once and ends nothing: only the manifest of the next key does")
    func stopWhileWaiting() async throws {
        try await take(6)
        device.serveStop(epoch: 2, approved: [1])
        for _ in 1...2 {
            let report = try await device.start()
            #expect(report.files == nil)
            #expect(report.place == "2.0")
            #expect(report.faults == [.floorDamaged])
            #expect(isDamaged)
        }
        // The stop is on the disk: a site that hides it brings nothing back.
        device.site.state.withLock { $0.roots = [:] }
        #expect(try await device.start().files == nil)
        device.serveKey(epoch: 3)
        device.publish(epoch: 3, version: 1, [9])
        #expect(try await device.start().files == [9])
        #expect(keptFloor?.epoch == 3)
    }

    @Test("A chain with a refused message ends nothing, since it may hide a stop")
    func refusedChain() async throws {
        try await take(6)
        device.site.serve(root: 2, device.signers[1].root(Payload.stop(epoch: 2, approved: [1])))
        let report = try await device.start()
        #expect(report.files == nil)
        #expect(report.faults == [.floorDamaged, .rootMessageRefused(epoch: 2, .signature)])
        #expect(isDamaged)
        device.serveStop(epoch: 2, approved: [1])
        #expect(try await device.start().place == "2.0")
    }

    @Test("While the state cannot be read either there is no trust, and the site ends nothing")
    func neitherReads() async throws {
        try await take(6)
        device.states.failure.withLock { $0 = Broken() }
        await #expect(throws: BankTrustError.floorUnreadable) { try await device.load() }
        await #expect(throws: BankTrustError.floorUnreadable) { try await device.start() }
        #expect(isDamaged)
        device.states.failure.withLock { $0 = nil }
        #expect(try await device.start().files == [6])
    }

    @Test("While the newest state cannot be read now the site ends nothing, though the one before it reads")
    func newestStateHidden() async throws {
        try await take(6, 7)
        device.publish(epoch: 1, version: 6, [6])
        device.states.hidden.withLock { $0 = [0] }
        await #expect(throws: BankTrustError.floorUnreadable) { try await device.load() }
        await #expect(throws: BankTrustError.floorUnreadable) { try await device.start() }
        #expect(isDamaged)
        device.states.hidden.withLock { $0 = [] }
        #expect(try await device.start().faults == [.floorDamaged, .manifestRefused(.belowFloor)])
    }

    @Test("While no state can be read now a site that hides a stop brings nothing back")
    func everyStateHidden() async throws {
        try await take(6)
        device.serveStop(epoch: 2, approved: [1])
        try await device.start()
        device.site.state.withLock { $0.roots = [:] }
        device.states.hidden.withLock { $0 = [0, 1] }
        await #expect(throws: BankTrustError.floorUnreadable) { try await device.start() }
        device.states.hidden.withLock { $0 = [] }
        let report = try await device.start()
        #expect(report.files == nil)
        #expect(report.place == "2.0")
    }

    @Test("A state older than the one that reads is not waited for, nor is a damaged one")
    func otherStatesHidden() async throws {
        try await take(6, 7)
        device.states.hidden.withLock { $0 = [1] }
        #expect(try await device.start().files == [7])

        damageFloor()
        device.states.hidden.withLock { $0 = [] }
        device.states.copies.withLock { $0[0] = .damaged }
        let report = try await device.start()
        #expect(report.files == [7])
        #expect(report.faults == [.floorDamaged, .stateUnreadable])
    }

    @Test("A process that knew the floor goes on with it, and writes it again")
    func knownFloor() async throws {
        device.publish(epoch: 1, version: 6, [6])
        let keeper = device.keeper
        _ = try await keeper.refresh()
        damageFloor()
        let report = try await keeper.load()
        #expect(report.files == [6])
        #expect(report.faults == [.floorDamaged])
        #expect(!isDamaged)

        // Also when the state is gone: nothing below that floor is taken.
        damageFloor()
        device.loseState()
        device.publish(epoch: 1, version: 5, [5])
        let rebuilding = try await keeper.refresh()
        #expect(rebuilding.files == nil)
        #expect(rebuilding.place == "1.6")
        #expect(rebuilding.faults == [.floorDamaged, .manifestRefused(.belowFloor)])
    }

    @Test("A floor that cannot be written over holds in this process, and the next launch waits again")
    func floorNotWritten() async throws {
        try await take(6)
        device.floors.saveFailure.withLock { $0 = Broken() }
        let keeper = device.keeper
        let healed = try await keeper.refresh()
        #expect(healed.files == [6])
        #expect(healed.faults == [.floorDamaged, .floorNotSaved])
        #expect(!healed.isSuccessfulCheck)
        #expect(try await keeper.load().files == [6])
        #expect(try await device.load().files == nil)
        device.floors.saveFailure.withLock { $0 = nil }
        #expect(try await keeper.load().faults == [.floorDamaged])
        #expect(try await device.load().files == [6])
    }

    @Test("A stop taken while waiting holds in this process when neither store has it, also once the floor reads again",
          arguments: [true, false])
    func heldStop(reads: Bool) async throws {
        try await take(6)
        device.serveStop(epoch: 2, approved: [1])
        device.states.saveFailure.withLock { $0 = Broken() }
        let keeper = device.keeper
        let report = try await keeper.refresh()
        #expect(report.files == nil)
        #expect(report.faults == [.floorDamaged, .stateNotSaved])
        // The site hides the stop, and gives the manifest from before it.
        device.site.state.withLock { $0.roots = [:] }
        if reads { device.floors.isDamaged.withLock { $0 = false } }
        let next = try await keeper.refresh()
        #expect(next.files == (reads ? [1] : nil))
        #expect(next.place == "2.0")
    }

    @Test("What was taken while waiting is written again until the state has it")
    func stateWrittenLater() async throws {
        try await take(6)
        device.publish(epoch: 1, version: 7, [7])
        device.states.saveFailure.withLock { $0 = Broken() }
        let keeper = device.keeper
        #expect(try await keeper.refresh().faults == [.floorDamaged, .stateNotSaved])
        #expect(try await device.load().files == nil)
        device.states.saveFailure.withLock { $0 = nil }
        #expect(try await keeper.load().faults.contains(.stateNotSaved) == false)
        #expect(try await device.load().files == [7])
    }

    @Test("A manifest that the disk has not kept yet is written with the floor")
    func manifestHeldForTheState() async throws {
        try await take(6)
        device.serveStop(epoch: 2, approved: [1])
        device.serveKey(epoch: 3)
        device.publish(epoch: 3, version: 1, [9])
        #expect(try await device.start().faults == [.floorDamaged])
        #expect(try await device.load().files == [9])
    }

    @Test("A stop that the disk had and lost while waiting still holds in this process")
    func stopLostFromTheDisk() async throws {
        try await take(6)
        device.serveStop(epoch: 2, approved: [1])
        let keeper = device.keeper
        #expect(try await keeper.refresh().faults == [.floorDamaged])
        device.loseState()
        device.site.state.withLock { $0.roots = [:] }
        let report = try await keeper.refresh()
        #expect(report.files == nil)
        #expect(report.place == "2.0")
    }

    @Test("When the disk lost the state meanwhile, the manifest that ends the wait is written with it")
    func stateLostWhileWaiting() async throws {
        try await take(6)
        let keeper = device.keeper
        _ = try await keeper.load()
        device.loseState()
        device.states.saveFailure.withLock { $0 = Broken() }
        #expect(try await keeper.refresh().faults == [.floorDamaged, .stateNotSaved])
        device.states.saveFailure.withLock { $0 = nil }
        _ = try await keeper.load()
        #expect(try await device.load().files == [6])
    }

    @Test("A cancelled check ends nothing")
    func cancelled() async throws {
        try await take(6)
        device.site.fail("manifest", CancellationError())
        await #expect(throws: CancellationError.self) { try await device.start() }
        #expect(isDamaged)
        #expect(try await device.load().files == nil)
    }
}
