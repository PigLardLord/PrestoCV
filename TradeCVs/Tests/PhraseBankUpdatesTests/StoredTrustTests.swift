import Foundation
import PhraseBankUpdates
import Testing

/// Rows 7 and 8 of the table, and what a new release does to a state the last one kept.
@Suite("Phrase bank updates - the state a device keeps")
struct StoredTrustTests {
    let device: Device

    init() throws { device = try Device() }

    private func corrupt(copy index: Int) {
        device.states.copies.withLock { $0[index] = .unreadable }
    }

    // MARK: 7. A stored state lost

    @Test("Row 7: a reinstall offline uses a bundle at the floor")
    func reinstall() async throws {
        _ = try await device.load()
        device.loseState()
        #expect(try await device.load().files == [1, 2])
    }

    @Test("Row 7: a bundle below the floor gives nothing, though it names files, until the site is read again")
    func bundleBelowFloor() async throws {
        device.publish(epoch: 1, version: 6, [3])
        try await device.start()
        device.loseState()
        let waiting = try await device.load()
        #expect(waiting.files == nil)
        #expect(waiting.place == "1.6")
        let rebuilt = try await device.start()
        #expect(rebuilt.files == [3])
        #expect(rebuilt.faults.isEmpty)
    }

    @Test("Row 7: at the floor only the manifest of the kept fingerprint passes, and nothing below it")
    func rebuildingKeepsTheFloor() async throws {
        device.publish(epoch: 1, version: 6, [3])
        try await device.start()
        device.loseState()
        for version in [5, 6] {
            device.publish(epoch: 1, version: version, [4])
            let report = try await device.start()
            #expect(report.files == nil)
            #expect(report.faults == [.manifestRefused(.belowFloor)])
        }
        device.publish(epoch: 1, version: 7, [4])
        #expect(try await device.start().files == [4])
    }

    @Test("Row 7: a bundle of the floor's version and another fingerprint gives nothing")
    func otherBundleAtTheFloor() async throws {
        try device.keepFloor(epoch: 1, version: 5, fingerprint: hash(9))
        #expect(try await device.load().files == nil)
    }

    @Test("Row 7: a floor left by a stop is met again only by that stop or what follows it")
    func rebuildingAfterStop() async throws {
        device.serveStop(epoch: 2, approved: [1])
        try await device.start()
        device.loseState()
        device.publish(epoch: 1, version: 60, [8])
        #expect(try await device.load().files == nil)
        #expect(try await device.start().files == [1])
        device.loseState()
        device.site.state.withLock { $0.roots = [:] }
        #expect(try await device.start().files == nil)
    }

    @Test("Row 7: a stop below the floor, served with nothing after it, brings no file back and keeps the floor")
    func replayedStop() async throws {
        device.serveStop(epoch: 2, approved: [1])
        device.serveKey(epoch: 3)
        device.publish(epoch: 3, version: 4, [7])
        try await device.start()
        device.loseState()
        device.site.state.withLock { $0.roots[3] = nil }
        let report = try await device.start()
        #expect(report.files == nil)
        #expect(report.place == "3.4")
        #expect(device.floors.kept.withLock { $0?.floor } == report.trust.floor)
        device.serveKey(epoch: 3)
        #expect(try await device.start().files == [7])
    }

    @Test("Row 7: a corrupted newest copy brings back no older one below the floor")
    func corruptedNewest() async throws {
        device.publish(epoch: 1, version: 6, [3])
        try await device.start()
        device.publish(epoch: 1, version: 7, [4])
        try await device.start()
        corrupt(copy: 0)
        let report = try await device.load()
        #expect(report.files == nil)
        #expect(report.faults == [.stateUnreadable, .stateRefused(.belowFloor)])
    }

    @Test("Row 7: the older copy is used when it stands at the floor")
    func olderCopyAtTheFloor() async throws {
        device.publish(epoch: 1, version: 6, [3])
        try await device.start()
        // The app ended between the state's write and the floor's.
        let floor = device.floors.kept.withLock { $0 }
        device.publish(epoch: 1, version: 7, [4])
        try await device.start()
        device.floors.kept.withLock { $0 = floor }
        #expect(try await device.load().files == [4])
        device.floors.kept.withLock { $0 = floor }
        corrupt(copy: 0)
        #expect(try await device.load().files == [3])
    }

    @Test("Row 7: a load raises the floor to a newer state that verifies")
    func raisesTheFloor() async throws {
        device.publish(epoch: 1, version: 6, [3])
        try await device.start()
        device.floors.kept.withLock { $0 = nil }
        let report = try await device.load()
        #expect(report.files == [3])
        #expect(device.floors.kept.withLock { $0?.floor } == report.trust.floor)
    }

    @Test("Every envelope is verified again at each load, and a state that does not hold together is refused")
    func refusedStates() async throws {
        let recovery = device.recovery
        let good = device.manifest(epoch: 1, version: 6, [3])
        let key2 = recovery.root(Payload.key(epoch: 2, device.signers[2]))
        let stop2 = recovery.root(Payload.stop(epoch: 2, approved: [1]))
        let stop3 = recovery.root(Payload.stop(epoch: 3, approved: [1]))
        let stop4 = recovery.root(Payload.stop(epoch: 4, approved: [1]))
        let forgedStop = device.signers[1].root(Payload.stop(epoch: 2, approved: [66]))
        let wrongEpoch = device.signers[1].manifest(Payload.manifest(epoch: 2, version: 6, hashes: [3]))
        let rows: [([Data], Data?, BankRefusal)] = [
            ([forgedStop], nil, .signature), ([], wrongEpoch, .epoch),
            ([key2], nil, .incomplete), ([stop2], good, .incomplete), ([key2], good, .signature),
            ([stop3], nil, .epoch), ([stop2, stop4], nil, .epoch), ([stop2, stop2], nil, .epoch),
            ([], device.manifest(epoch: 1, version: 5, [66]), .belowFloor),
        ]
        for (messages, manifest, refusal) in rows {
            let device = try Device()
            let state = StoredBankState(generation: 1, rootMessages: messages, manifest: manifest)
            device.states.copies.withLock { $0 = [.state(state)] }
            let report = try await device.load()
            #expect(report.faults == [.stateRefused(refusal)])
            #expect(report.files == [1, 2])
        }
    }

    @Test("A state with more than 8 MiB of messages is refused")
    func oversizedState() async throws {
        let messages = (2...87).map { epoch in
            let message = device.recovery.root(Payload.stop(epoch: epoch, approved: [1]))
            return message + Data(repeating: 0x20, count: BankLimits.rootMessage - message.count)
        }
        let state = StoredBankState(generation: 1, rootMessages: messages, manifest: nil)
        device.states.copies.withLock { $0 = [.state(state)] }
        #expect(try await device.load().faults == [.stateRefused(.chainTooLong)])
    }

    @Test("A kept manifest the release's key did not sign is left, and the floor says if the bundle takes its place")
    func manifestOfAnotherKey() async throws {
        let forged = device.signers[2].manifest(Payload.manifest(epoch: 1, version: 6, hashes: [66]))
        let state = StoredBankState(generation: 1, rootMessages: [], manifest: forged)
        device.states.copies.withLock { $0 = [.state(state)] }
        #expect(try await device.load().files == [1, 2])
        try device.keepFloor(epoch: 1, version: 6, fingerprint: hash(9))
        let report = try await device.load()
        #expect(report.files == nil)
        #expect(report.faults == [.stateRefused(.belowFloor)])
    }

    @Test("A manifest accepted under a wrong label is there at the next launch: the label decides nothing")
    func wrongLabel() async throws {
        for label in ["0123456789abcdef", device.signers[2].key.id] {
            let device = try Device()
            device.site.serve(manifest: device.signers[1].envelope(
                Payload.manifest(epoch: 1, version: 6, hashes: [3]), as: "PrestoCV phrase bank v1", label: label))
            #expect(try await device.start().files == [3])
            let report = try await device.load()
            #expect(report.files == [3])
            #expect(report.faults.isEmpty)
        }
    }

    @Test("A floor that cannot be read stops the load, and is never taken for none")
    func unreadableFloor() async throws {
        device.floors.failure.withLock { $0 = Broken() }
        await #expect(throws: BankTrustError.floorUnreadable) { try await device.load() }
    }

    @Test("A store that cannot be read is reported, and the floor still holds")
    func unreadableStore() async throws {
        device.publish(epoch: 1, version: 6, [3])
        try await device.start()
        device.states.failure.withLock { $0 = Broken() }
        let report = try await device.load()
        #expect(report.files == nil)
        #expect(report.faults == [.stateUnreadable])
    }

    @Test("A cancellation of a store passes through")
    func cancelledStores() async throws {
        device.states.failure.withLock { $0 = CancellationError() }
        await #expect(throws: CancellationError.self) { try await device.load() }
        device.floors.failure.withLock { $0 = CancellationError() }
        await #expect(throws: CancellationError.self) { try await device.load() }
    }

    // MARK: 8. A new recovery key, and other releases

    @Test("Row 8: a release of a new generation drops the old state and floor, whatever they were")
    func newGeneration() async throws {
        device.publish(epoch: 1, version: 90, [3])
        try await device.start()
        var next = device
        next.generation = 2
        let report = try await next.load()
        #expect(report.files == [1, 2])
        #expect(report.place == "1.5")
        #expect(report.faults.isEmpty)
        #expect(next.floors.kept.withLock { $0?.generation } == 2)
    }

    @Test("Row 8: a floor of a later generation gives nothing and is not written over")
    func laterGeneration() async throws {
        try device.keepFloor(epoch: 1, version: 1, fingerprint: hash(9), generation: 2)
        await #expect(throws: BankTrustError.laterGeneration) { try await device.load() }
        #expect(device.floors.kept.withLock { $0?.generation } == 2)
    }

    @Test("Row 8: a copy that says it is of a later generation is refused alone, since nothing in it proves it")
    func laterCopy() async throws {
        device.publish(epoch: 1, version: 6, [3])
        try await device.start()
        let state = StoredBankState(generation: 2, rootMessages: [], manifest: nil)
        device.states.copies.withLock { $0 = [.state(state)] + $0 }
        let report = try await device.load()
        #expect(report.files == [3])
        #expect(report.faults == [.stateRefused(.generation)])
        device.states.copies.withLock { $0 = [.state(state)] }
        device.floors.kept.withLock { $0 = nil }
        #expect(try await device.load().files == [1, 2])
    }

    @Test("A release of a later epoch replaces the state below it, with no fault")
    func laterRelease() async throws {
        device.publish(epoch: 1, version: 9, [3])
        try await device.start()
        var next = device
        next.releaseEpoch = 2
        next.bundle = device.manifest(epoch: 2, version: 1, [7])
        let report = try await next.load()
        #expect(report.files == [7])
        #expect(report.place == "2.1")
        #expect(report.faults.isEmpty)
    }

    @Test("A release of the device's own epoch keeps a newer manifest and leaves an older one")
    func releaseOfTheSameEpoch() async throws {
        device.serveKey(epoch: 2)
        device.publish(epoch: 2, version: 4, [3])
        try await device.start()
        var next = device
        next.releaseEpoch = 2
        next.bundle = device.manifest(epoch: 2, version: 3, [7])
        #expect(try await next.load().files == [3])
        next.bundle = device.manifest(epoch: 2, version: 5, [7])
        let report = try await next.load()
        #expect(report.files == [7])
        #expect(report.faults.isEmpty)
    }

    @Test("A release keeps the messages above its own epoch: a stop there still holds")
    func stopAboveTheRelease() async throws {
        device.serveKey(epoch: 2)
        device.serveStop(epoch: 3, approved: [7])
        try await device.start()
        var next = device
        next.releaseEpoch = 2
        next.bundle = device.manifest(epoch: 2, version: 1, [7, 8])
        let report = try await next.load()
        #expect(report.files == [7])
        #expect(report.trust.epoch == 3)
    }

    // MARK: The floor's own form

    @Test("A floor holds a fingerprint exactly when it has a version")
    func floorForm() throws {
        let fingerprint = try #require(BankHash(hash(1)))
        #expect(BankFloor(epoch: 1, version: 0, fingerprint: nil) != nil)
        #expect(BankFloor(epoch: 1, version: 1, fingerprint: fingerprint) != nil)
        #expect(BankFloor(epoch: 1, version: 1, fingerprint: nil) == nil)
        #expect(BankFloor(epoch: 1, version: 0, fingerprint: fingerprint) == nil)
        #expect(BankFloor(epoch: 0, version: 0, fingerprint: nil) == nil)
        #expect(BankFloor(epoch: 1, version: -1, fingerprint: fingerprint) == nil)
    }
}
