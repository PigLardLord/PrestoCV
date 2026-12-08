import Testing
import Foundation
import DiagnosticLogging
import DiagnosticLoggingTestSupport
import PrestoCVDomain
import PrestoCVApplication
@testable import PrestoCVPersistence

/// What the store writes to the diagnostic log (ADR 0030, ADR 0043): a file it sets aside as damaged, as a notice that the
/// support file keeps, with a token for the reason and never a file name or a word of the CV.
@Suite("The log of the CV store")
struct StoreLoggingTests {

    private let secret = "Zebrafink"

    @Test("a damaged file set aside logs a notice with the reason as a token")
    func quarantined() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let logger = RecordingLogger()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: dir.appendingPathComponent(fileName(id2)))

        _ = try await repo(dir, logger: logger).list()

        let entry = try #require(logger.entry("store.quarantined"))
        #expect(entry.level == .notice)
        #expect(entry.category == LogCategory("store"))
        #expect(entry.fields == [.token("reason", "noEnvelope")])
    }

    @Test("each reason of a damaged file has its own token")
    func reasons() {
        #expect(CorruptReason("no schemaVersion envelope").token.description == "noEnvelope")
        #expect(CorruptReason("no draft version envelope").token.description == "noDraftEnvelope")
        #expect(CorruptReason("id does not match file name").token.description == "idMismatch")
        #expect(CorruptReason("not a CV file").token.description == "notACVFile")
        #expect(CorruptReason("draft place").token.description == "draft")
        #expect(CorruptReason("skill level 9").token.description == "invalid")
        #expect(CorruptReason("size limits").token.description == "invalid")
    }

    @Test("a file that cannot be set aside logs an error, and the CVs still list")
    func quarantineFailed() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let logger = RecordingLogger()
        let r = repo(dir, logger: logger)
        _ = try await r.create(named("Ada"))
        try Data("x".utf8).write(to: dir.appendingPathComponent("Quarantine"))   // a file where the folder should be
        try Data("{".utf8).write(to: dir.appendingPathComponent(fileName(id2)))

        _ = try await r.list()

        let entry = try #require(logger.entry("store.quarantineFailed"))
        #expect(entry.level == .error)
        #expect(entry.fields == [.token("reason", "noEnvelope")])
        #expect(logger.entry("store.quarantined") == nil)
    }

    @Test("a file that cannot be set aside is logged once per file and run, not at every listing")
    func quarantineFailedOnce() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let logger = RecordingLogger()
        let r = repo(dir, logger: logger)
        _ = try await r.create(named("Ada"))
        try Data("x".utf8).write(to: dir.appendingPathComponent("Quarantine"))
        try Data("{".utf8).write(to: dir.appendingPathComponent(fileName(id2)))

        _ = try await r.list()
        _ = try await r.list()
        #expect(logger.entries("store.quarantineFailed").count == 1)

        try Data("{".utf8).write(to: dir.appendingPathComponent("33333333-3333-3333-3333-333333333333.cv.json"))
        _ = try await r.list()
        #expect(logger.entries("store.quarantineFailed").count == 2)
        #expect(try await repo(dir, logger: logger).list().issues.count == 2)
        #expect(logger.entries("store.quarantineFailed").count == 4)   // a new run reports both again
    }

    @Test("a healthy store, a newer file and an unreadable one log nothing")
    func quiet() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let logger = RecordingLogger()
        let r = repo(dir, logger: logger)
        _ = try await r.create(named("Ada"))
        let newer = "33333333-3333-3333-3333-333333333333"
        try Data(fileJSON(id: newer, version: 2).utf8).write(to: dir.appendingPathComponent(newer + ".cv.json"))

        _ = try await r.list()

        #expect(logger.entries.isEmpty)
    }

    @Test("no line holds a word of the CV or a file name")
    func noContent() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let logger = RecordingLogger()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // A damaged file whose text holds the secret, and a skill level the reason would have named
        let body = fileJSON(personal: personal("fullName", "\"\(secret)\""), sections: ["skills": #"[{"name":"\#(secret)","level":9}]"#])
        try Data(body.utf8).write(to: dir.appendingPathComponent(fileName(id1)))
        try Data(("{" + secret).utf8).write(to: dir.appendingPathComponent(fileName(id2)))

        _ = try await repo(dir, logger: logger).list()

        #expect(!logger.entries.isEmpty)
        for entry in logger.entries {
            #expect(!entry.line.contains(secret))
            #expect(!entry.line.contains(".cv.json"))
            #expect(!entry.line.contains(id1.raw.uuidString))
        }
    }
}
