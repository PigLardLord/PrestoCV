import DiagnosticLoggingTestSupport
import Foundation
import PrestoCVDomain
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach
@testable import PrestoCVCoachFiles

/// The files of the coach's session byte for byte (#1042): those version 1.2 wrote, which never change, and the one of
/// a session with a text not sent.
enum CoachSessionBytes {
    /// The cook's session of `CoachFileFixtures.halfway(_:)`, as 1.2 wrote it.
    static let withTrade = #"{"answers":[{"answer":{"kind":"text","text":"Trattoria da Ada"},"question":"employer"},"#
        + #"{"answer":{"kind":"text","text":"Anna Rossi"},"question":"name"},"#
        + #"{"answer":{"choice":"roleName:feminine","kind":"choice"},"question":"roleForm"},"#
        + #"{"answer":{"kind":"text","text":"12"},"question":"years"}],"changed":"2026-12-11T14:41:00Z","#
        + #""language":"it","market":"it-IT","questions":"it","schemaVersion":1,"#
        + #""seed":"5A1E5A1E-0000-4000-8000-000000000874","skipped":["jobCity"],"#
        + #""started":"2026-12-11T14:40:00Z","trade":"cook"}"#
    /// The same with no trade, as 1.2 wrote it.
    static let withoutTrade = #"{"answers":[{"answer":{"kind":"text","text":"Trattoria da Ada"},"#
        + #""question":"employer"},"#
        + #"{"answer":{"kind":"text","text":"Anna Rossi"},"question":"name"},{"answer":{"kind":"text","#
        + #""text":"Cuoca di linea"},"question":"roleForm"},{"answer":{"kind":"text","text":"12"},"#
        + #""question":"years"}],"changed":"2026-12-11T14:41:00Z","language":"it","market":"it-IT","#
        + #""questions":"it","schemaVersion":1,"seed":"5A1E5A1E-0000-4000-8000-000000000874","#
        + #""skipped":["jobCity"],"started":"2026-12-11T14:40:00Z"}"#
    /// The session with no trade and two texts not sent.
    static let withUnsent = #"{"schemaVersion":2,"session":"# + withoutTrade
        + #","unsent":"#
        + #"[{"language":"en","question":"roleForm","text":"Head cook\nand baker "},{"question":"startYear","#
        + #""text":"20"}]}"#
    /// The session with no trade, two words added to a multiple pick, one in another language, and a text in its field.
    static let withAdded = #"{"schemaVersion":2,"session":"# + withoutTrade
        + #","unsent":[{"question":"qualities","text":"Pun"},"#
        + #"{"added":true,"question":"qualities","text":"Paziente"},"#
        + #"{"added":true,"language":"en","question":"qualities","text":"Curious"}]}"#
}

@Suite("The coach's texts not sent, in the session's file")
struct CoachUnsentFilesTests {
    private let fixtures = CoachFileFixtures.self

    private func text(_ world: World) -> String? { world.bytes().map { String(decoding: $0, as: UTF8.self) } }

    private func withUnsent() throws -> PendingCoachSession {
        var pending = try fixtures.halfway(nil)
        pending.unsent = [
            .startYear: Unsent(field: UnsentText(text: "20", leftIn: nil)),
            .roleForm: Unsent(field: UnsentText(text: "Head cook\nand baker ", leftIn: .english)),
        ]
        return pending
    }

    @Test("A session with no text not sent is written byte for byte as 1.2 wrote it, and 1.2's file reads the same",
          arguments: [(true, CoachSessionBytes.withTrade), (false, CoachSessionBytes.withoutTrade)])
    func released(hasTrade: Bool, bytes: String) async throws {
        let world = World()
        defer { world.remove() }
        let pending = try fixtures.halfway(hasTrade ? fixtures.cookForm() : nil)
        try await world.store().save(pending)
        #expect(text(world) == bytes)
        try world.write(bytes)
        #expect(try await world.store().load(thisYear: fixtures.thisYear) == fixtures.asStored(pending))
    }

    @Test("An address the CV refuses, in a file of 1.2 or of the version after it, is read and asked again (#1043)",
          arguments: [CoachSessionBytes.withoutTrade, CoachSessionBytes.withUnsent])
    func refusedAddress(bytes: String) async throws {
        let world = World()
        defer { world.remove() }
        let address = #"{"answer":{"kind":"text","text":"anna@example"},"question":"email"},"#
        try world.write(bytes.replacing(#""answers":["#, with: #""answers":["# + address))

        let loaded = try #require(try await world.store().load(thisYear: fixtures.thisYear))
        #expect(loaded.session.answer(for: .email) == .text("anna@example"))
        let resumed = loaded.askingRefusedContactsAgain(thisYear: fixtures.thisYear)

        #expect(resumed.session.answer(for: .email) == nil)
        #expect(resumed.unsent[.email] == Unsent(field: UnsentText(text: "anna@example", leftIn: nil)))
        #expect(resumed.session.answer(for: .name) == .text("Anna Rossi"))
        try await world.store().save(resumed)
        #expect(try await world.store().load(thisYear: fixtures.thisYear) == resumed)
    }

    @Test("The texts not sent come back with their questions and languages, and are no answers")
    func unsent() async throws {
        let world = World()
        defer { world.remove() }
        let pending = try withUnsent()
        try await world.store().save(pending)
        let loaded = try #require(try await world.store().load(thisYear: fixtures.thisYear))
        #expect(loaded.unsent == pending.unsent)
        #expect(loaded.session == pending.session)
        #expect(text(world) == CoachSessionBytes.withUnsent)
    }

    @Test("The words added to a multiple pick come back in order, with its field and without", arguments: [true, false])
    func added(hasField: Bool) async throws {
        let world = World()
        defer { world.remove() }
        var pending = try fixtures.halfway(nil)
        let words = [UnsentText(text: "Paziente", leftIn: nil), UnsentText(text: "Curious", leftIn: .english)]
        let field = hasField ? UnsentText(text: "Pun", leftIn: nil) : nil
        pending.unsent = [.qualities: Unsent(field: field, added: words)]
        try await world.store().save(pending)
        let bytes = CoachSessionBytes.withAdded
        #expect(text(world) == (hasField ? bytes : bytes.replacingOccurrences(
            of: #"{"question":"qualities","text":"Pun"},"#, with: "")))
        #expect(try await world.store().load(thisYear: fixtures.thisYear)?.unsent == pending.unsent)
    }

    @Test("Once nothing is unsent the file is again as 1.2 wrote it, over one with a text not sent")
    func backToReleased() async throws {
        let world = World()
        defer { world.remove() }
        let store = try world.store()
        try await store.save(try withUnsent())
        try await store.save(try fixtures.halfway(nil))
        #expect(text(world) == CoachSessionBytes.withoutTrade)
        try await store.save(try withUnsent())
        try await store.remove()
        #expect(world.bytes() == nil)
    }

    @Test("A file with a text not sent is of a newer schema for 1.2, which leaves it as it is")
    func olderApp() async throws {
        let world = World()
        defer { world.remove() }
        try await world.store().save(try withUnsent())
        guard case .newer(2) = CoachFileBytes.read(world.file, maxBytes: CoachSessionFiles.maxBytes, version: 1) else {
            Issue.record("1.2 would not leave it alone"); return
        }
    }

    @Test("A text of a question the coach no longer asks is ignored")
    func notAsked() async throws {
        let world = World()
        defer { world.remove() }
        var pending = try fixtures.halfway(nil)
        pending.unsent = [.flag("haccp"): Unsent(field: UnsentText(text: "x", leftIn: nil))]
        try await world.store().save(pending)
        let loaded = try #require(try await world.store().load(thisYear: fixtures.thisYear))
        #expect(loaded.unsent.isEmpty)
    }

    @Test("A text far longer than any answer is left out, and the answers are kept")
    func tooLong() async throws {
        let world = World()
        defer { world.remove() }
        var pending = try fixtures.halfway(nil)
        pending.unsent = [
            .startYear: Unsent(field: UnsentText(text: String(repeating: "a", count: 65_537), leftIn: nil)),
        ]
        try await world.store().save(pending)
        #expect(text(world) == CoachSessionBytes.withoutTrade)
        pending.unsent = [
            .startYear: Unsent(field: UnsentText(text: String(repeating: "a", count: 65_536), leftIn: nil)),
        ]
        try await world.store().save(pending)
        #expect(try await world.store().load(thisYear: fixtures.thisYear)?.unsent == pending.unsent)
    }

    @Test("A file of schema 2 that does not read is damaged, as one of schema 1", arguments: [
        (#""unsent":["#, #""other":1,"unsent":["#, "notACoachFile"),
        (#""text":"20""#, #""text":"20","colour":"blue""#, "notACoachFile"),
        (#""text":"20""#, #""text":"20","language":null"#, "notACoachFile"),
        (#""text":"20""#, #""text":"20","language":"it""#, "invalid"),
        (#""language":"en""#, #""language":"EN""#, "invalid"),
        (#""text":"20""#, #""text":" ""#, "invalid"),
        (#""question":"startYear""#, #""question":"roleForm""#, "invalid"),
        (#""question":"startYear""#, #""question":"""#, "invalid"),
        (#""questions":"it""#, #""questions":"IT""#, "invalid"),
        (#""text":"20""#, #""added":false,"text":"20""#, "notACoachFile"),
        (#""schemaVersion":1"#, #""schemaVersion":2"#, "invalid"),
    ])
    func damaged(old: String, new: String, reason: String) async throws {
        let world = World()
        defer { world.remove() }
        let damaged = CoachSessionBytes.withUnsent.replacingOccurrences(of: old, with: new)
        try #require(damaged != CoachSessionBytes.withUnsent)
        try world.write(damaged)
        await #expect(throws: CoachSessionFailure.corrupt(quarantined: true)) {
            _ = try await world.store().load(thisYear: fixtures.thisYear)
        }
        let entry = try #require(world.logger.entry("coach.session.quarantined"))
        #expect(entry.fields.first?.value == .token(reason))
    }

    @Test("A file of schema 2 with nothing unsent is damaged: it has one form, schema 1")
    func noneUnsent() async throws {
        let world = World()
        defer { world.remove() }
        try world.write(#"{"schemaVersion":2,"session":\#(CoachSessionBytes.withoutTrade),"unsent":[]}"#)
        await #expect(throws: CoachSessionFailure.corrupt(quarantined: true)) {
            _ = try await world.store().load(thisYear: fixtures.thisYear)
        }
    }
}
