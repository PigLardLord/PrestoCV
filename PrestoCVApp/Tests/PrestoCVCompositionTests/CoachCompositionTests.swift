import DiagnosticTrace
import DiagnosticTraceTestSupport
import Foundation
import PrestoCVApplication
import PrestoCVCoachFiles
import PrestoCVDomain
import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCVsBundled
import TradeCoach
@testable import PrestoCVComposition

/// The coach as the composition builds it (#874): its forms from the app's bundle, its session in a folder of the
/// app's, and "Erase everything" reaching that session.
@MainActor
@Suite("The coach in the composition")
struct CoachCompositionTests {
    private func composition(
        _ paths: AppPaths, gate: TraceLaunchGate = .asking(FixedDistribution(.production))
    ) async throws -> Composition {
        let counter = CompositionTests.CompileCounter()
        return try CompositionTests.ready(await Composition.make(
            CompositionTests.inputs(paths, compileRules: CompositionTests.counting(counter), gate: gate)))
    }

    /// No test here checks that the coach stays off the network: the import rules of
    /// `Tools/ArchitectureCheck/rules.json` do, as they let `PrestoCVCoachFiles` import no network module
    /// (`FoundationNetworking`). The one port that reaches the network, the site of the phrase bank's updates,
    /// is off unless the composition is given its pins (`BankUpdatesTests`). Foundation's own `URLSession` on Apple's platforms is
    /// left to review.
    @Test("The coach lists the trades the app bundles, in every market")
    func coachIsLocal() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let composition = try await composition(paths)

        for market in Market.allCases {
            let bundled = await BundledTradeForms().trades(in: market)
            let listed = await composition.coachForms.trades(in: market)
            #expect(listed.map(\.trade) == bundled.trades.map(\.id), "\(market)")
        }
    }

    /// The gates of a launch, by how the app was installed: only a test build has the corrections (#993).
    private nonisolated static let installs: [(name: String, hasCorrections: Bool)] = [
        ("debug", true), ("sandbox", true), ("production", false), ("xcode", false), ("unverified", false),
    ]

    @Test("Every install offers the coach at once; only a test build has the corrections", arguments: installs)
    func offeredByInstall(name: String, hasCorrections: Bool) async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let gate = DistributionAnswer(rawValue: name).map { TraceLaunchGate.asking(FixedDistribution($0)) } ?? .debug
        let composition = try await composition(paths, gate: gate)
        let screens = composition.screens
        let firstRun = screens.makeFirstRun()
        #expect(firstRun.entries.first == .coach, "Before anything is read")
        await firstRun.load()
        #expect(firstRun.entries.prefix(2) == [.coach, .importCV])

        var cv = CV(id: CVID(UUID()), title: "Marta", personal: PersonalDetails(
            fullName: "Marta", summary: "Controllo le bolle e gestisco il magazino."))
        cv.setLanguage(DocumentLanguage("it"))
        cv = try await composition.repository.create(cv)
        let shell = screens.makeShell(
            list: screens.makeCVList(untitled: "", barUntitled: "", barNewCV: "", numbered: { title, _ in title }),
            firstRun: firstRun, copyTitle: { $0 }, fileNamePattern: { _ in "CV %@" }, coachWords: { key, _ in key },
            languageComesBefore: { $0.tag < $1.tag }, support: supportStub)
        #expect(shell.open(.stored(CVReference(identity: cv.id.raw))) == .left)
        await shell.editor?.load()
        let corrections = try #require(shell.corrections)
        await corrections.load()

        #expect(corrections.card == (hasCorrections ? .corrections(1) : nil))
        #expect(corrections.isInTheMenu == hasCorrections)
        #expect(shell.exportNotice.isEmpty == !hasCorrections)
    }

    @Test("The launch removes the coach's record of a CV that is gone, and keeps the one of a CV in the store")
    func launchRemovesOrphanedRecords() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let first = try await composition(paths)
        await first.recordsCleanUp.value
        let cv = try await first.repository.create(CV(id: CVID(UUID()), title: "Marta"))
        for id in [cv.id, CVID(UUID())] {
            try await first.coachSessions.save(CoachRecord(
                cv: id, market: .italy, trade: "nurse", gender: nil, years: nil, qualifications: [:]))
        }

        let second = try await composition(paths)
        await second.recordsCleanUp.value

        #expect(await second.coachSessions.recorded() == [cv.id])
    }

    @Test("Deleting a CV from the list removes the coach's record beside it, and leaves the others")
    func listDeletionRemovesTheRecord() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let composition = try await composition(paths)
        await composition.recordsCleanUp.value
        let kept = try await composition.repository.create(CV(id: CVID(UUID()), title: "Kept"))
        let deleted = try await composition.repository.create(CV(id: CVID(UUID()), title: "Deleted"))
        for id in [kept.id, deleted.id] {
            try await composition.coachSessions.save(CoachRecord(
                cv: id, market: .italy, trade: "nurse", gender: nil, years: nil, qualifications: [:]))
        }
        let list = composition.screens.makeCVList(
            untitled: "Untitled", barUntitled: "Untitled", barNewCV: "New", numbered: { "\($0) \($1)" })
        await list.load()

        await list.delete(try #require(list.rows.first { $0.title == "Deleted" }).reference)

        #expect(list.rows.map(\.title) == ["Kept"])
        #expect(await composition.coachSessions.recorded() == [kept.id])
    }

    @Test("The profile proposed for a CV comes from the record beside it, and a no is kept there")
    func proposesFromTheRecord() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let composition = try await composition(paths)
        await composition.recordsCleanUp.value
        var cv = CV(id: CVID(UUID()), title: "Marta")
        cv.setLanguage(DocumentLanguage("it"))
        cv = try await composition.repository.create(cv)
        try await composition.coachSessions.save(CoachRecord(
            cv: cv.id, market: .italy, trade: nil, gender: nil, years: 5, qualifications: [:],
            profile: ProfileRecord(qualities: [], aboutThem: nil, choice: .none)))
        let list = composition.screens.makeCVList(
            untitled: "Untitled", barUntitled: "Untitled", barNewCV: "New", numbered: { "\($0) \($1)" })
        let shell = composition.screens.makeShell(
            list: list, firstRun: composition.screens.makeFirstRun(), copyTitle: { $0 },
            fileNamePattern: { _ in "CV %@" }, coachWords: { key, _ in key }, languageComesBefore: { $0.tag < $1.tag },
            support: supportStub)
        #expect(shell.open(.stored(CVReference(identity: cv.id.raw))) == .left)
        let editor = try #require(shell.editor), profile = try #require(shell.proposedProfile)
        await editor.load()
        await profile.load()
        #expect(profile.proposal?.text == "5 anni di esperienza.")

        await profile.keep()

        let kept = await composition.coachSessions.record(of: cv.id)
        #expect(kept?.profile?.choice.declined == ["5 anni di esperienza."])
    }

    @Test("Erase everything removes the coach's session closed halfway")
    func eraseEverythingRemovesTheSession() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let composition = try await composition(paths)
        var session = CoachSession(script: Script.withoutForm(
            searchedFor: "", languages: ["it", "en", "de", "es", "fr", "pt"]))
        try session.handle(.answer(.text("Marta Galli")), thisYear: 2026)
        let pending = PendingCoachSession(
            language: try #require(DocumentLanguage("it")), questions: .english, leftIn: [:], market: .italy,
            seed: CVID(UUID()), form: nil, session: session, started: Date(timeIntervalSince1970: 1_797_000_000),
            changed: Date(timeIntervalSince1970: 1_797_000_060))
        try await composition.coachSessions.save(pending)
        #expect(try await composition.coachSessions.load(thisYear: 2026) == pending)
        #expect(FileManager.default.fileExists(atPath: paths.coach.appendingPathComponent("session.json").path),
                "the session is kept in the app's coach folder")

        #expect(try await composition.eraseEverything() == .erased(1))
        #expect(try await composition.coachSessions.load(thisYear: 2026) == nil)
        #expect(!FileManager.default.fileExists(atPath: paths.coach.appendingPathComponent("session.json").path))
    }
}
