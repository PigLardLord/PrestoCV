import Foundation
import PrestoCVApplication
import PrestoCVCoachFiles
import PrestoCVDomain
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
    private func composition(_ paths: AppPaths) async throws -> Composition {
        let counter = CompositionTests.CompileCounter()
        return try CompositionTests.ready(await Composition.make(
            CompositionTests.inputs(paths, compileRules: CompositionTests.counting(counter))))
    }

    @Test("The coach reads the bundled forms and keeps its session in the app's folder: no network port reaches it")
    func coachIsLocal() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let composition = try await composition(paths)

        for market in Market.allCases {
            let bundled = await BundledTradeForms().trades(in: market)
            let listed = await composition.coachForms.trades(in: market)
            #expect(listed.map(\.trade) == bundled.trades.map(\.id), "\(market)")
        }
        let store = Dictionary(Mirror(reflecting: composition.coachSessions).children.compactMap { child in
            child.label.map { ($0, child.value) }
        }, uniquingKeysWith: { first, _ in first })
        #expect(Set(store.keys.filter { !$0.hasPrefix("$") }) == ["folder", "forms", "logger"],
                "the session store holds a folder, the forms and the log")
        #expect(store["folder"] as? URL == paths.coach)
        #expect(store["forms"] is BundledCoachForms)
        let forms = Mirror(reflecting: composition.coachForms).children.map { "\(type(of: $0.value))" }
        #expect(forms.first == "BundledTradeForms", "the coach's forms are read from the bundle")
    }

    @Test("Erase everything removes the coach's session closed halfway")
    func eraseEverythingRemovesTheSession() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let composition = try await composition(paths)
        var session = CoachSession(script: Script.withoutForm(searchedFor: ""))
        try session.handle(.answer(.text("Marta Galli")), thisYear: 2026)
        let pending = PendingCoachSession(market: .italy, seed: CVID(UUID()), form: nil, session: session,
                                          started: Date(timeIntervalSince1970: 1_797_000_000),
                                          changed: Date(timeIntervalSince1970: 1_797_000_060))
        try await composition.coachSessions.save(pending)
        #expect(try await composition.coachSessions.load(thisYear: 2026) == pending)

        #expect(try await composition.eraseEverything() == .erased(1))
        #expect(try await composition.coachSessions.load(thisYear: 2026) == nil)
        #expect(!FileManager.default.fileExists(atPath: paths.coach.appendingPathComponent("session.json").path))
    }
}
