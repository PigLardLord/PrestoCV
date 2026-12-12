import DiagnosticEvents
import DiagnosticLogging
import DiagnosticTrace
import Foundation
import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Synchronization
import Testing
@testable import PrestoCVComposition

/// The factory of the Settings sheet's view models: what the launch read about the app reaches the sheet, and the
/// Licences screen reads the notices through the file adapter.
@MainActor
@Suite("The settings factory")
struct SettingsFactoryTests {
    nonisolated private static let notices = Data("""
    {"licences": [{"id": "Apache-2.0", "name": "Apache License 2.0", "text": "The licence."}],
     "notices": [{"id": "prestocv", "title": "PrestoCV", "licence": "Apache-2.0", "thirdParty": false,
                  "text": "The notice."}]}
    """.utf8)

    /// The factory over the launch's facts, a closed trace, no tips and an empty record, but what a test gives.
    private static func factory(
        facts: SettingsFactory.Facts = CompositionTests.settings, trace: TraceAccess = TraceDiagnosticsTests.closedTrace(),
        tips: any TipsListening = NoTips(), support: any SupportFileReading = EmptySupport(),
        mail: any MailAvailability = NoMail()
    ) -> SettingsFactory {
        SettingsFactory(facts: facts, trace: trace, tips: tips, support: support, mail: mail)
    }

    @Test("Contact support writes to the launch's address, and asks the device the launch was given about mail")
    func supportFromTheLaunch() async {
        let mail = Self.factory(mail: CanMail()).makeSupport(subject: { version, build in "\(version) \(build)" })
        let noMail = Self.factory(mail: NoMail()).makeSupport(subject: { version, build in "\(version) \(build)" })

        await mail.load()
        await noMail.load()

        #expect(mail.supportAddress == "help@example.org")
        #expect(mail.offersMailWithFile && !mail.offersAddressAndShare)
        #expect(!noMail.offersMailWithFile && noMail.offersAddressAndShare)
    }

    @Test("The tip jar asks the tips the launch made")
    func tipJarFromTheLaunch() async {
        let factory = Self.factory()
        let tips = factory.makeTips()
        #expect(tips.state == .loading)
        await tips.load()
        #expect(tips.state == .unavailable(.notAllowed))
    }

    @Test("Settings shows the facts the launch read")
    func settingsFromTheFacts() async throws {
        let settings = Self.factory().makeSettings()
        await settings.appear()

        #expect(settings.supportAddress == "help@example.org")
        #expect(settings.appName == "PrestoCV")
        #expect(settings.groups.map(\.kind) == [.support, .tips, .legal, .openSource, .about])
        let source = try #require(URL(string: "https://example.org/source"))
        #expect(settings.groups[3].rows == [.openSourceStatement, .licences, .sourceCode(source)])
        #expect(settings.groups[4].rows == [.version("1.0"), .build("1")])
    }

    // MARK: The tips row (#737)

    @Test("Settings has the tips row from the first frame, whatever the store answers")
    func tipsRowWhateverTheStoreAnswers() {
        let answers: [Result<[TipOffer], TipFailure>] = [
            .success([TipOffer(size: .small, price: "€1,99")]), .success([]), .failure(.unreachable), .failure(.failed),
            .failure(.notAllowed),
        ]
        for answer in answers {
            let tips = StoreTips(answer)
            let settings = Self.factory(tips: tips).makeSettings()

            #expect(settings.groups.contains { $0.kind == .tips }, "\(answer)")
        }
    }

    @Test("Settings has the tips row for a device that cannot pay, and asks the store nothing")
    func tipsRowAsksNothing() async {
        let tips = StoreTips(.success([TipOffer(size: .large, price: "€9,99")]), canPay: false)
        let settings = Self.factory(tips: tips).makeSettings()

        await settings.appear()

        #expect(settings.groups.contains { $0.kind == .tips })
        #expect(tips.offersAsked == 0)
    }

    @Test("Licences reads the notices the launch hands over, through the file adapter")
    func licencesFromTheNotices() async {
        let facts = SettingsFactory.Facts(
            supportAddress: "help@example.org", privacyPolicy: nil, sourceCode: nil, version: "1.0", build: "1",
            appName: "PrestoCV", notices: { Self.notices }
        )
        let licences = Self.factory(facts: facts).makeLicences()

        await licences.load()

        #expect(licences.state == .loaded)
        #expect(licences.rows.map(\.title) == ["PrestoCV"])
        #expect(licences.othersState == .noOthers)
    }

    @Test("Diagnostics lists the runs the trace stored, and Settings offers the row once the gate is open")
    func diagnosticsFromTheTrace() async {
        let started = Date(timeIntervalSince1970: 1_800_000_000)
        let access = TraceAccess(
            isOn: { true },
            reader: TraceReaderFake(runs: [TraceRunListing(id: UUID(), kind: .aiDraft, started: started, outcome: .finished, summary: "S")])
        )
        let factory = Self.factory(trace: access)
        let settings = factory.makeSettings()
        let diagnostics = factory.makeDiagnostics()

        await settings.appear()
        await diagnostics.load()

        #expect(settings.groups.last?.kind == .diagnostics)
        #expect(diagnostics.rows.map(\.started) == [started])
        #expect(diagnostics.summary == "S")
    }

    @Test("Two Diagnostics screens, one in each window, over the composition's trace: neither removes the files the other offers")
    func diagnosticsScreensKeepTheirOwnCopies() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("SettingsFactoryTests-\(UUID().uuidString)", isDirectory: true)
        let paths = AppPaths(root: base.appendingPathComponent("Root", isDirectory: true), temporary: base)
        defer { try? FileManager.default.removeItem(at: base) }
        await InventedTraceRuns.store(into: paths)
        let device = DeviceFacts(appVersion: "1.0", build: "1", systemVersion: "26.5", family: .iPhone, model: "iPhone17,1")
        let chain = TraceChain(
            directory: paths.trace, shareDirectory: paths.traceShare, gate: .debug, device: device, log: SilentLogger(), after: nil
        )
        await chain.settle()
        let factory = Self.factory(trace: chain.access)
        let window = factory.makeDiagnostics()
        let otherWindow = factory.makeDiagnostics()
        func offered(_ files: [URL]) -> Bool { !files.isEmpty && files.allSatisfy { FileManager.default.fileExists(atPath: $0.path) } }

        await window.load()
        await otherWindow.load()
        let files = window.shareFiles
        #expect(window.selection == InventedTraceRuns.draftID)
        #expect(offered(files))

        await otherWindow.select(InventedTraceRuns.importID)
        #expect(offered(files), "Another window's choice leaves these files")
        #expect(offered(otherWindow.shareFiles))
        await otherWindow.finish()
        #expect(offered(files), "Another window's close leaves these files")

        await window.finish()
        #expect(!files.contains { FileManager.default.fileExists(atPath: $0.path) })
    }
}

/// A store with a given answer about its offers, which counts the questions and can change its answer.
private final class StoreTips: TipsListening {
    private struct State {
        var result: Result<[TipOffer], TipFailure>
        var asked = 0
    }
    private let state: Mutex<State>
    let canPay: Bool

    init(_ result: Result<[TipOffer], TipFailure>, canPay: Bool = true) {
        state = Mutex(State(result: result))
        self.canPay = canPay
    }

    var offersAsked: Int { state.withLock { $0.asked } }

    func start() {}
    func offers() async throws(TipFailure) -> [TipOffer] {
        try state.withLock { state -> Result<[TipOffer], TipFailure> in
            state.asked += 1
            return state.result
        }.get()
    }
    @MainActor func watched(_ window: TipWindow) -> TipWindow { window }
    func purchase(_ size: TipSize, in window: TipWindow) async throws(TipFailure) -> TipPurchase { throw .notAllowed }
}

/// A support port with an empty record, for the tests that do not look at it.
struct EmptySupport: SupportFileReading {
    struct NoCopy: Error {}

    func file() async -> SupportFile { SupportFile(text: "", record: .empty) }
    func clear() async throws {}
    func copy(of text: String) async throws -> SharedFile { throw NoCopy() }
    func copy(ofCV data: Data) async throws -> SharedFile { throw NoCopy() }
    func remove(_ copy: SharedFile) async {}
}
