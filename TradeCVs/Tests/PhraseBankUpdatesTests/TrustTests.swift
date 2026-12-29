import Foundation
import PhraseBankUpdates
import Testing

/// The table of ADR 0048, section 3, row by row, through the ports in memory.
@Suite("Phrase bank updates - the trust table")
struct TrustTests {
    let device: Device

    init() throws { device = try Device() }

    // MARK: 1. Bootstrap

    @Test("Row 1: a fresh install uses the bundled manifest's files and keeps its floor")
    func bootstrap() async throws {
        let report = try await device.load()
        #expect(report.files == [1, 2])
        #expect(report.place == "1.5")
        #expect(report.faults.isEmpty)
        let kept = device.floors.kept.withLock { $0 }
        #expect(kept == KeptBankFloor(generation: 1, floor: report.trust.floor))
    }

    @Test("Row 1: a bundle that is missing, broken or of another epoch gives no trust state")
    func brokenBundle() async throws {
        var device = device
        let bundles: [(Data?, BankRefusal?)] = [
            (nil, nil), (Data("{".utf8), .syntax), (device.manifest(epoch: 2, version: 1, [1]), .epoch),
        ]
        for (bundle, refusal) in bundles {
            device.bundle = bundle
            await #expect(throws: BankTrustError.bundle(refusal)) { try await device.load() }
        }
    }

    // MARK: 2. Publish

    @Test("Row 2: a newer manifest becomes the current list and is there at the next load")
    func publish() async throws {
        device.publish(epoch: 1, version: 6, [3, 2])
        let report = try await device.start()
        #expect(report.files == [3, 2])
        #expect(report.place == "1.6")
        #expect(report.faults.isEmpty)
        #expect(device.site.requests == ["root 2", "manifest"])
        #expect(try await device.load() == report)
    }

    @Test("Row 2: the same manifest again changes nothing and writes nothing")
    func replaySame() async throws {
        device.publish(epoch: 1, version: 6, [3])
        let first = try await device.start()
        let copies = device.states.copies.withLock { $0 }
        #expect(try await device.start() == first)
        #expect(device.states.copies.withLock { $0 } == copies)
    }

    @Test("Row 2: an older manifest, replayed, is refused")
    func rollback() async throws {
        device.publish(epoch: 1, version: 7, [3])
        try await device.start()
        device.publish(epoch: 1, version: 6, [4])
        let report = try await device.start()
        #expect(report.files == [3])
        #expect(report.faults == [.manifestRefused(.belowFloor)])
    }

    @Test("Row 2: another manifest of the floor's own version is refused, the bundle's included")
    func sameVersion() async throws {
        device.publish(epoch: 1, version: 5, [3])
        #expect(try await device.start().faults == [.manifestRefused(.belowFloor)])
        device.publish(epoch: 1, version: 6, [3])
        try await device.start()
        device.publish(epoch: 1, version: 6, [4])
        let report = try await device.start()
        #expect(report.files == [3])
        #expect(report.faults == [.manifestRefused(.belowFloor)])
    }

    @Test("Row 2: a manifest of another epoch, by another key or changed after its signature is refused")
    func wrongManifests() async throws {
        let ahead = device.signers[1].manifest(Payload.manifest(epoch: 2, version: 9, hashes: [3]))
        let foreign = device.signers[2].manifest(Payload.manifest(epoch: 1, version: 9, hashes: [3]))
        let recovery = device.recovery.manifest(Payload.manifest(epoch: 1, version: 9, hashes: [3]))
        let tampered = Data(String(decoding: device.manifest(epoch: 1, version: 9, [3]), as: UTF8.self)
            .replacingOccurrences(of: #"\"version\":9"#, with: #"\"version\":8"#).utf8)
        let rows: [(Data, BankRefusal)] = [
            (ahead, .epoch), (foreign, .signature), (recovery, .signature), (tampered, .signature),
            (Data(repeating: 0x20, count: BankLimits.manifest + 1), .tooLarge),
        ]
        for (envelope, refusal) in rows {
            device.site.serve(manifest: envelope)
            let report = try await device.start()
            #expect(report.files == [1, 2])
            #expect(report.faults == [.manifestRefused(refusal)])
        }
    }

    // MARK: 3. Planned key change

    @Test("Row 3: a key and the manifest of its epoch come in one switch, at any version")
    func keyChange() async throws {
        device.serveKey(epoch: 2)
        device.publish(epoch: 2, version: 4, [7])
        let report = try await device.start()
        #expect(report.files == [7])
        #expect(report.place == "2.4")
        #expect(try await device.load() == report)
        device.publish(epoch: 1, version: 99, [8])
        #expect(try await device.start().files == [7])
    }

    @Test("Row 3: without a manifest of its epoch by its key, a key changes nothing")
    func keyAlone() async throws {
        device.publish(epoch: 1, version: 6, [3])
        try await device.start()
        device.serveKey(epoch: 2)
        let foreign = device.signers[1].manifest(Payload.manifest(epoch: 2, version: 1, hashes: [8]))
        let rows: [(Data?, BankTrustFault)] = [
            (nil, .manifestMissing), (device.manifest(epoch: 1, version: 7, [8]), .manifestRefused(.signature)),
            (foreign, .manifestRefused(.signature)),
        ]
        for (envelope, fault) in rows {
            device.site.serve(manifest: envelope)
            let report = try await device.start()
            #expect(report.files == [3])
            #expect(report.trust.epoch == 1)
            #expect(report.faults == [fault])
        }
        device.publish(epoch: 2, version: 1, [7])
        #expect(try await device.start().files == [7])
    }

    // MARK: 4. Stop and restart

    @Test("Row 4: a stop leaves only the bundled files it names, at once, and asks for no manifest")
    func stop() async throws {
        device.publish(epoch: 1, version: 6, [3, 2, 1])
        try await device.start()
        device.serveStop(epoch: 2, approved: [3, 2])
        let before = device.site.requests.count
        let report = try await device.start()
        #expect(report.files == [2])
        #expect(report.place == "2.0")
        #expect(report.faults.isEmpty)
        #expect(Array(device.site.requests[before...]) == ["root 2", "root 3"])
        #expect(try await device.load() == report)
    }

    @Test("Row 4: a stop that names nothing leaves nothing, which is not waiting for the site")
    func emptyStop() async throws {
        device.serveStop(epoch: 2, approved: [])
        #expect(try await device.start().files == [])
    }

    @Test("Row 4: after a stop only a new key with its manifest brings files back")
    func restart() async throws {
        device.serveStop(epoch: 2, approved: [1])
        try await device.start()
        device.publish(epoch: 1, version: 50, [8])
        #expect(try await device.start().files == [1])
        device.serveKey(epoch: 3)
        #expect(try await device.start().files == [1])
        device.publish(epoch: 3, version: 1, [7])
        let report = try await device.start()
        #expect(report.files == [7])
        #expect(try await device.load() == report)
    }

    @Test("Row 4: a stop holds when the site fails, or the check is cancelled, right after it")
    func stopThenFailure() async throws {
        for error in [Broken(), CancellationError()] as [any Error] {
            let device = try Device()
            device.serveStop(epoch: 2, approved: [1])
            device.site.fail("root 3", error)
            if error is CancellationError {
                await #expect(throws: CancellationError.self) { try await device.start() }
            } else {
                #expect(try await device.start().faults == [.siteUnreachable])
            }
            #expect(try await device.load().files == [1])
        }
    }

    // MARK: 5. A suspected misuse

    @Test("Row 5: a stop undoes a misused key's huge version, and its key signs nothing more")
    func misuse() async throws {
        device.publish(epoch: 1, version: ChangedPayload.maximum, [66])
        #expect(try await device.start().files == [66])
        device.serveStop(epoch: 2, approved: [1, 2])
        device.serveKey(epoch: 3)
        #expect(try await device.start().files == [1, 2])
        device.publish(epoch: 3, version: 1, [7])
        #expect(try await device.start().files == [7])
    }

    // MARK: 6. Catch-up

    @Test("Row 6: a device that missed publications, keys and a stop takes the newest manifest")
    func catchUp() async throws {
        device.serveKey(epoch: 2)
        device.serveStop(epoch: 3, approved: [1])
        device.serveKey(epoch: 4)
        device.serveKey(epoch: 5)
        device.publish(epoch: 5, version: 1, [7])
        let report = try await device.start()
        #expect(report.files == [7])
        #expect(report.place == "5.1")
        #expect(try await device.load() == report)
    }

    @Test("Row 6: without the last key's manifest, the stop applies and the keys after it wait")
    func catchUpWaits() async throws {
        device.serveKey(epoch: 2)
        device.serveStop(epoch: 3, approved: [1])
        device.serveKey(epoch: 4)
        device.serveKey(epoch: 5)
        device.publish(epoch: 4, version: 1, [7])
        let report = try await device.start()
        #expect(report.files == [1])
        #expect(report.trust.epoch == 3)
        #expect(report.faults == [.manifestRefused(.signature)])
        #expect(try await device.load().files == [1])
    }

    @Test("Row 6: a message that skips an epoch, repeats one, or is not signed by the recovery key ends the chain")
    func brokenChain() async throws {
        let recovery = device.recovery
        let tampered = Data(String(decoding: recovery.root(Payload.stop(epoch: 2, approved: [1])), as: UTF8.self)
            .replacingOccurrences(of: hash(1), with: hash(2)).utf8)
        let rows: [(Data, BankRefusal)] = [
            (recovery.root(Payload.stop(epoch: 3, approved: [])), .epoch),
            (recovery.root(Payload.stop(epoch: 1, approved: [])), .epoch),
            (device.signers[1].root(Payload.stop(epoch: 2, approved: [])), .signature),
            (tampered, .signature),
            (Data(repeating: 0x20, count: BankLimits.rootMessage + 1), .tooLarge),
        ]
        device.serveStop(epoch: 3, approved: [])
        device.publish(epoch: 1, version: 6, [3])
        for (message, refusal) in rows {
            device.site.serve(root: 2, message)
            let report = try await device.start()
            #expect(report.files == [3])
            #expect(report.trust.epoch == 1)
            #expect(report.faults == [.rootMessageRefused(epoch: 2, refusal)])
        }
        #expect(!device.site.requests.contains("root 3"))
    }

    @Test("Row 6: past 8 MiB of messages the stops apply and the keys wait")
    func fullChain() async throws {
        #expect(BankLimits.chain == 8_388_608)
        func full(_ payload: String) -> Data {
            let message = device.recovery.root(payload)
            return message + Data(repeating: 0x20, count: BankLimits.rootMessage - message.count)
        }
        // 85 messages of 96 KiB fit in 8 MiB: 84 stops and a key, epochs 2 to 86.
        for epoch in 2...85 { device.site.serve(root: epoch, full(Payload.stop(epoch: epoch, approved: [2]))) }
        device.site.serve(root: 86, full(Payload.key(epoch: 86, device.signers[2])))
        device.site.serve(root: 87, full(Payload.key(epoch: 87, device.signers[3])))
        device.site.serve(manifest: device.signers[3].manifest(Payload.manifest(epoch: 87, version: 1, hashes: [7])))
        let report = try await device.start()
        #expect(report.files == [2])
        #expect(report.trust.epoch == 85)
        #expect(report.faults == [.rootMessageRefused(epoch: 87, .chainTooLong), .manifestRefused(.signature)])
        // What the device kept counts at the next check too.
        #expect(try await device.start().faults == report.faults)
    }

    @Test("A site that gives no answer changes nothing, and a cancellation passes through")
    func noAnswer() async throws {
        for request in ["root 2", "manifest"] {
            let device = try Device()
            device.publish(epoch: 1, version: 6, [3])
            device.site.fail(request, Broken())
            let report = try await device.start()
            #expect(report.files == [1, 2])
            #expect(report.faults == [.siteUnreachable])
            device.site.fail(request, CancellationError())
            await #expect(throws: CancellationError.self) { try await device.start() }
        }
    }
}
