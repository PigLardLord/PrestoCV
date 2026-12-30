import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Foundation
@testable import PrestoCVCoachFiles
import PrestoCVApplication
import PrestoCVDomain
import PrestoCVWorkflowPorts
import Testing

/// What a CV made with the coach keeps beside it, on the real file system (#720).
@Suite("The coach's records")
struct CoachRecordFilesTests {
    private static let cv = CoachFileFixtures.seed
    private static let record = CoachRecord(
        cv: cv, market: .italy, trade: "nurse", gender: .feminine, years: 6,
        qualifications: ["opi-registration": false, "bls-d": true],
        profile: ProfileRecord(
            qualities: [.init(label: "Precisione", token: "precision"), .init(label: "Pazienza", token: nil)],
            aboutThem: "Lavoro bene\ncon tutti.",
            choice: ProfileChoice(
                declined: ["6 anni di esperienza."],
                used: UsedProfile(before: "", text: "Sono «precisa»\ne puntuale.", isEdited: true))))

    private static func folder(_ world: World) -> URL { world.folder.appendingPathComponent("Records", isDirectory: true) }
    private static func file(_ world: World) -> URL { folder(world).appendingPathComponent("\(cv.raw.uuidString).json") }

    private static func write(_ text: String, in world: World) throws {
        try FileManager.default.createDirectory(at: folder(world), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file(world))
    }

    @Test("A record reads back after a relaunch, is replaced by the next, and goes when removed")
    func roundTrip() async throws {
        let world = World()
        defer { world.remove() }
        #expect(await (try world.store()).record(of: Self.cv) == nil)
        try await world.store().removeRecord(of: Self.cv)
        try await world.store().save(Self.record)
        #expect(await (try world.store()).record(of: Self.cv) == Self.record)
        let nothingSaid = ProfileRecord(qualities: [], aboutThem: nil, choice: .none)
        let bare = [
            CoachRecord(cv: Self.cv, market: .italy, trade: "cook", gender: nil, years: nil, qualifications: [:]),
            CoachRecord(cv: Self.cv, market: .italy, trade: nil, gender: nil, years: 3, qualifications: [:],
                        profile: nothingSaid),
            CoachRecord(cv: Self.cv, market: nil, trade: nil, gender: nil, years: nil, qualifications: [:],
                        profile: nothingSaid),
        ]
        for record in bare {
            try await world.store().save(record)
            #expect(await (try world.store()).record(of: Self.cv) == record)
        }
        #expect(await (try world.store()).recorded() == [Self.cv])
        try await world.store().removeRecord(of: Self.cv)
        #expect(await (try world.store()).recorded().isEmpty)
        #expect(world.logger.entries("coach.record.unread").isEmpty)
    }

    @Test("The records and the session are kept apart, and Erase everything removes both")
    func besideTheSession() async throws {
        let world = World()
        defer { world.remove() }
        let store = try world.store()
        try await store.save(try CoachFileFixtures.halfway(nil))
        try await store.save(Self.record)
        try await store.remove()
        #expect(await store.record(of: Self.cv) == Self.record)
        try await store.save(try CoachFileFixtures.halfway(nil))
        #expect(await store.eraseAll() == EraseAllReport(erased: 2))
        #expect(await store.recorded().isEmpty)
    }

    static let good = """
        {"schemaVersion": 1, "cv": "\(cv.raw.uuidString)", "market": "it-IT", "trade": "nurse", "years": 6,
         "qualifications": {"bls-d": true}}
        """

    private static let goodUse = #""declined": [], "used": {"before": "", "text": "Sono precisa.", "edited": false}"#

    static let goodProfile = good.replacing(": 1,", with: ": 2,").replacing(
        "}}", with: #"}, "profile": {"qualities": [{"label": "Pazienza"}], "declined": []}}"#)

    @Test("A record of schema 1 reads with no profile, keeps what it says through a change, and is schema 2 then")
    func schema1() async throws {
        let world = World()
        defer { world.remove() }
        try Self.write(Self.good, in: world)
        let read = CoachRecord(cv: Self.cv, market: .italy, trade: "nurse", gender: nil, years: 6,
                               qualifications: ["bls-d": true])
        #expect(await (try world.store()).record(of: Self.cv) == read)
        try await world.store().change(recordOf: Self.cv) { $0.qualifications = [:] }
        #expect(try String(contentsOf: Self.file(world), encoding: .utf8).contains(#""schemaVersion":2"#))
        #expect(await (try world.store()).record(of: Self.cv)?.trade == "nurse")
    }

    @Test("A record of schema 2 with a profile reads; one with a part that does not is damaged", arguments: [
        (goodProfile, true), (goodProfile.replacing("label", with: "name"), false),
        (goodProfile.replacing("Pazienza", with: ""), false), (goodProfile.replacing("[]", with: "[1]"), false),
        (goodProfile.replacing("declined", with: "refused"), false),
        (goodProfile.replacing(#""declined": []"#, with: goodUse), true),
        (goodProfile.replacing(#""declined": []"#, with: goodUse.replacing("Sono precisa.", with: "")), false),
        (goodProfile.replacing(#""declined": []"#, with: goodUse.replacing(#", "edited": false"#, with: "")), false),
        (goodProfile.replacing(#""declined": []"#, with: goodUse.replacing("before", with: "old")), false),
        (goodProfile.replacing(#""market": "it-IT", "#, with: ""), false),
        (goodProfile.replacing(#", "trade": "nurse""#, with: ""), true),
        (goodProfile.replacing(": 2,", with: ": 1,"), false),
        (good.replacing(#", "trade": "nurse""#, with: ""), false),
    ])
    func profile(text: String, reads: Bool) async throws {
        let world = World()
        defer { world.remove() }
        try Self.write(text, in: world)
        #expect((await (try world.store()).record(of: Self.cv) != nil) == reads)
    }

    @Test("A damaged record is no record, stays in the list for the launch, and the next save writes over it", arguments: [
        "{", #"{"schemaVersion": 1}"#, good.replacing("it-IT", with: "xx-XX"), good.replacing("nurse", with: ""),
        good.replacing(": 6", with: ": -1"), good.replacing(#""years""#, with: #""age""#),
        good.replacing(cv.raw.uuidString, with: "5A1E5A1E-0000-4000-8000-000000000875"),
        good.replacing(#""years": 6"#, with: #""gender": "x""#), good.replacing("true", with: "1"),
    ])
    func damaged(text: String) async throws {
        let world = World()
        defer { world.remove() }
        try Self.write(Self.good, in: world)
        #expect(await (try world.store()).record(of: Self.cv)?.years == 6, "the text reads before it is damaged")
        try Self.write(text, in: world)
        #expect(await (try world.store()).record(of: Self.cv) == nil)
        #expect(world.logger.entry("coach.record.unread")?.fields.first?.value == .token("damaged"))
        #expect(await (try world.store()).recorded() == [Self.cv])
        try await world.store().save(Self.record)
        #expect(await (try world.store()).record(of: Self.cv) == Self.record)
    }

    @Test("A change is made on the record in the file; a CV with none stays without, and one that does not read fails")
    func change() async throws {
        let world = World()
        defer { world.remove() }
        let store = try world.store(), other = try world.store()
        try await store.change(recordOf: Self.cv) { $0.qualifications = [:] }
        #expect(await store.recorded().isEmpty)
        try await store.save(Self.record)
        try await other.change(recordOf: Self.cv) { $0.qualifications["bls-d"] = false }
        try await store.change(recordOf: Self.cv) { $0.qualifications["opi-registration"] = true }
        #expect(await store.record(of: Self.cv)?.qualifications == ["opi-registration": true, "bls-d": false])
        try Self.write("{", in: world)
        await #expect(throws: CoachRecordFailure.self) {
            try await store.change(recordOf: Self.cv) { $0.qualifications = [:] }
        }
        #expect(try String(contentsOf: Self.file(world), encoding: .utf8) == "{")
        #expect(world.logger.entry("coach.record.notWritten")?.fields.first?.value == .token("change"))
    }

    @Test("A record of a newer app is no record, and a save leaves it as it is")
    func newer() async throws {
        let world = World()
        defer { world.remove() }
        let text = #"{"schemaVersion": 3, "other": true}"#
        try Self.write(text, in: world)
        #expect(await (try world.store()).record(of: Self.cv) == nil)
        await #expect(throws: CoachRecordFailure.self) { try await world.store().save(Self.record) }
        #expect(FileManager.default.contents(atPath: Self.file(world).path) == Data(text.utf8))
        #expect(world.logger.entry("coach.record.notWritten")?.fields.first?.value == .token("save"))
    }

    @Test("A link in place of the records' folder is never gone through")
    func link() async throws {
        let world = World()
        defer { world.remove() }
        try FileManager.default.createDirectory(at: world.elsewhere, withIntermediateDirectories: true)
        try Data(Self.good.utf8).write(to: world.elsewhere.appendingPathComponent(Self.file(world).lastPathComponent))
        try FileManager.default.createDirectory(at: world.folder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: Self.folder(world), withDestinationURL: world.elsewhere)
        let store = try world.store()
        #expect(await store.record(of: Self.cv) == nil)
        #expect(await store.recorded().isEmpty)
        await #expect(throws: CoachRecordFailure.self) { try await store.save(Self.record) }
        await #expect(throws: CoachRecordFailure.self) { try await store.removeRecord(of: Self.cv) }
        #expect(world.elsewhereNames() == [Self.file(world).lastPathComponent])
    }

    @Test("The longest texts a CV holds are kept beside it, whatever their letters; a longer one is not", arguments: [
        ("\"", 10_000, true), ("\n", 10_000, true), ("è", 8192, true), ("👩🏽‍🍳", 900, true),
        ("a", 10_001, false), ("è", 8193, false),
    ])
    func caps(letter: String, count: Int, isKept: Bool) async throws {
        let world = World()
        defer { world.remove() }
        // The end tells the two texts apart
        let text = String(repeating: letter, count: count - 1)
        var record = Self.record
        record.profile = ProfileRecord(
            qualities: record.profile?.qualities ?? [], aboutThem: String(repeating: letter, count: count),
            choice: ProfileChoice(
                declined: [text], used: UsedProfile(before: text + letter, text: text, isEdited: false)))
        do { try await world.store().save(record) } catch { #expect(!isKept) }
        #expect(await (try world.store()).record(of: Self.cv) == (isKept ? record : nil))
    }

    @Test("A record that would not read back is not written")
    func refused() async throws {
        let world = World()
        defer { world.remove() }
        let unnamed = CoachRecord(cv: Self.cv, market: .italy, trade: "", gender: nil, years: nil, qualifications: [:])
        await #expect(throws: CoachRecordFailure.self) { try await world.store().save(unnamed) }
        #expect(!FileManager.default.fileExists(atPath: Self.file(world).path))
    }
}
