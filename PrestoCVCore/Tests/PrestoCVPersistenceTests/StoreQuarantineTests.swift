import Testing
import Foundation
#if canImport(Glibc)
import Glibc
#elseif canImport(Android)
import Android
#elseif canImport(Darwin)
import Darwin
#endif
import DiagnosticLogging
import DiagnosticLoggingTestSupport
import PrestoCVDomain
import PrestoCVApplication
@testable import PrestoCVPersistence
import PrestoCVCoreTestSupport

/// What a listing does with the damaged files it finds, and what the quarantine then holds: no copy is ever lost.
@Suite("The quarantine of the CV store")
struct StoreQuarantineTests {
    private let id3 = CVID(UUID(uuidString: "33333333-3333-3333-3333-333333333333")!)
    private let noEnvelope = "no schemaVersion envelope"

    /// A store's folder with nothing in it.
    private func store() throws -> (dir: URL, quarantine: URL) {
        let dir = tempDir()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (dir, dir.appendingPathComponent("Quarantine", isDirectory: true))
    }

    private func names(_ directory: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    }

    private func text(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    private func modified(_ url: URL) throws -> Date? {
        try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date
    }

    // MARK: Setting aside

    @Test("damaged files are set aside, reported and logged in the order of their names, each with its own reason")
    func orderOfNames() async throws {
        let (dir, quarantine) = try store(); defer { try? FileManager.default.removeItem(at: dir) }
        try Data("{".utf8).write(to: dir.appendingPathComponent(fileName(id3)))
        try Data(fileJSON(id: id1.raw.uuidString).utf8).write(to: dir.appendingPathComponent(fileName(id2)))
        try Data(#"{"schemaVersion":1}"#.utf8).write(to: dir.appendingPathComponent(fileName(id1)))
        let logger = RecordingLogger()
        let r = repo(dir, logger: logger)

        let listing = try await r.list()

        #expect(listing.cvs.isEmpty)
        #expect(listing.issues == [.corrupt(file: fileName(id1), reason: "not a CV file"),
                                   .corrupt(file: fileName(id2), reason: "id does not match file name"),
                                   .corrupt(file: fileName(id3), reason: noEnvelope)])
        #expect(logger.entries.map(\.line) == ["store.quarantined reason=notACVFile", "store.quarantined reason=idMismatch",
                                               "store.quarantined reason=noEnvelope"])
        #expect(try names(quarantine) == [fileName(id1), fileName(id2), fileName(id3)])
        #expect(try await r.quarantined().map(\.id) == [id1, id2, id3], "each entered after the one before it")
    }

    @Test("a name already taken in the quarantine: every earlier copy stays as it was, and the new one takes the next number")
    func takenName() async throws {
        let (dir, quarantine) = try store(); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        for copy in ["{first", "{second", "{third"] {
            try Data(copy.utf8).write(to: dir.appendingPathComponent(fileName(id1)))
            #expect(try await r.list().issues == [.corrupt(file: fileName(id1), reason: noEnvelope)])
        }
        #expect(try names(quarantine) == ["1~" + fileName(id1), "2~" + fileName(id1), fileName(id1)].sorted())
        #expect(try text(quarantine.appendingPathComponent(fileName(id1))) == "{first")
        #expect(try text(quarantine.appendingPathComponent("1~" + fileName(id1))) == "{second")
        #expect(try text(quarantine.appendingPathComponent("2~" + fileName(id1))) == "{third")
    }

    @Test("a file set aside is dated by the store's clock, to the whole second")
    func enteredAt() async throws {
        let (dir, _) = try store(); defer { try? FileManager.default.removeItem(at: dir) }
        try Data("{".utf8).write(to: dir.appendingPathComponent(fileName(id1)))
        let r = repo(dir, clock: FixedTimeSource(Date(timeIntervalSince1970: 1_700_000_000.75)))
        _ = try await r.list()
        #expect(try await r.quarantined() == [QuarantinedFile(name: fileName(id1), id: id1, enteredAt: Date(timeIntervalSince1970: 1_700_000_000))])
    }

    @Test("a damaged file that cannot be moved stays with its bytes, the others still list, and it is set aside once it can be",
          .enabled(if: !isRoot, "a root process can write to a read-only folder, so nothing would fail"))
    func cannotMove() async throws {
        let (dir, quarantine) = try store()
        defer { chmod(quarantine.path, 0o755); try? FileManager.default.removeItem(at: dir) }
        let entered = Date(timeIntervalSince1970: 1_700_000_000), logger = RecordingLogger()
        let r = repo(dir, clock: FixedTimeSource(entered), logger: logger)
        _ = try await r.create(named("Ada"))
        let damaged = dir.appendingPathComponent(fileName(id2))
        try Data("{damaged".utf8).write(to: damaged)
        try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: true)
        chmod(quarantine.path, 0o555)

        let refused = try await r.list()
        #expect(refused.cvs.map(\.id) == [id1])
        #expect(refused.issues == [.quarantineFailed(file: fileName(id2))])
        #expect(try text(damaged) == "{damaged")
        #expect(try modified(damaged) == entered, "dated before the move, so that no copy enters the quarantine with an old date")

        chmod(quarantine.path, 0o755)
        #expect(try await r.list().issues == [.corrupt(file: fileName(id2), reason: noEnvelope)])
        #expect(!FileManager.default.fileExists(atPath: damaged.path))
        #expect(try text(quarantine.appendingPathComponent(fileName(id2))) == "{damaged")
        #expect(logger.entries.map(\.line) == ["store.quarantineFailed reason=noEnvelope", "store.quarantined reason=noEnvelope"])
    }

    @Test("a file logged as not set aside is not logged again in the same run, even after a copy of it was set aside")
    func failsAgain() async throws {
        let (dir, quarantine) = try store(); defer { try? FileManager.default.removeItem(at: dir) }
        let logger = RecordingLogger()
        let r = repo(dir, logger: logger)
        let damaged = dir.appendingPathComponent(fileName(id1))
        for isBlocked in [true, false, true] {
            if isBlocked { try Data("x".utf8).write(to: quarantine) }                     // a file where the folder should be
            try Data("{".utf8).write(to: damaged)
            let issue: StoreIssue = isBlocked ? .quarantineFailed(file: fileName(id1)) : .corrupt(file: fileName(id1), reason: noEnvelope)
            #expect(try await r.list().issues == [issue])
            try FileManager.default.removeItem(at: quarantine)
        }
        #expect(logger.entries.map(\.line) == ["store.quarantineFailed reason=noEnvelope", "store.quarantined reason=noEnvelope"])
    }

    @Test("a quarantine that is a link: the damaged file stays with its bytes and its date, and nothing goes through the link")
    func linked() async throws {
        let (dir, quarantine) = try store(); let elsewhere = tempDir()
        defer { try? FileManager.default.removeItem(at: dir); try? FileManager.default.removeItem(at: elsewhere) }
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: quarantine, withDestinationURL: elsewhere)
        let damaged = dir.appendingPathComponent(fileName(id1)), old = Date(timeIntervalSince1970: 1_000)
        try Data("{damaged".utf8).write(to: damaged)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: damaged.path)
        let r = repo(dir)

        #expect(try await r.list().issues == [.quarantineFailed(file: fileName(id1))])
        #expect(try text(damaged) == "{damaged")
        #expect(try modified(damaged) == old)
        #expect(try names(elsewhere).isEmpty)
        await #expect(throws: RepositoryError.storeUnavailable(.notADirectory)) { _ = try await r.quarantined() }
    }

    @Test("a listing with nothing damaged makes no quarantine")
    func nothingDamaged() async throws {
        let (dir, quarantine) = try store(); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        _ = try await r.create(named("Ada"))
        #expect(try await r.list().issues.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: quarantine.path))
    }

    // MARK: What the quarantine holds

    /// Files in the quarantine by their dates, in seconds.
    private func plant(_ files: [(name: String, enteredAt: TimeInterval)], in quarantine: URL) throws {
        try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: true)
        for file in files {
            let url = quarantine.appendingPathComponent(file.name)
            try Data("{".utf8).write(to: url)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: file.enteredAt)], ofItemAtPath: url.path)
        }
    }

    @Test("quarantined() lists the oldest first, then by name, and leaves out a name no quarantine makes")
    func listed() async throws {
        let (dir, quarantine) = try store(); defer { try? FileManager.default.removeItem(at: dir) }
        try plant([(fileName(id1), 3_000), (fileName(id3), 1_000), (fileName(id2), 1_000), ("notes.txt", 500)], in: quarantine)
        let files = try await repo(dir).quarantined()
        #expect(files.map(\.id) == [id2, id3, id1])
        #expect(files.map(\.enteredAt.timeIntervalSince1970) == [1_000, 1_000, 3_000])
    }

    @Test("the purge keeps a file that entered at the very date it is given")
    func purgeAtTheDate() async throws {
        let (dir, quarantine) = try store(); defer { try? FileManager.default.removeItem(at: dir) }
        try plant([(fileName(id1), 999), (fileName(id2), 1_000)], in: quarantine)
        #expect(try await repo(dir).purgeQuarantine(olderThan: Date(timeIntervalSince1970: 1_000)) == 1)
        #expect(try names(quarantine) == [fileName(id2)])
    }
}
