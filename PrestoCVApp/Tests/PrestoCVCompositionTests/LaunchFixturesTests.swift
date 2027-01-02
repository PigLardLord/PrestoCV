#if DEBUG
import CVDrafting
import CVDraftingFoundationModels
import CVDraftingSpellChecker
import DiagnosticLogging
import DiagnosticTrace
import Foundation
import PrestoCVApplication
import PrestoCVDomain
import PrestoCVLegacyLeftovers
import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
@testable import PrestoCVComposition

/// The launch arguments of a Debug build, parsed once into a typed value (R13: codes, not sentences).
@Suite("The launch fixtures of a Debug build")
struct LaunchFixturesTests {
    private static let program = "/path/to/PrestoCVNext"

    private static func seed(_ files: [String: String]) throws -> String {
        try JSONEncoder().encode(files).base64EncodedString()
    }

    @Test("A launch with no fixture argument keeps the device storage and the gate of the build")
    func plainLaunch() throws {
        let fixtures = try LaunchFixtures.parse([Self.program])
        #expect(fixtures == LaunchFixtures(storage: .device, seed: [:], distribution: nil, unknownArguments: []))
        #expect(!fixtures.withoutSamples)
    }

    @Test("A named storage is read as the name")
    func namedStorage() throws {
        let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextStorage", "relaunch-1"])
        #expect(fixtures.storage == .named("relaunch-1"))
    }

    @Test("The empty storage argument asks for a new folder")
    func emptyStorage() throws {
        #expect(try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage"]).storage == .empty)
    }

    @Test("The seed is a map from file name to content, read from its base 64 form")
    func seedFiles() throws {
        let files = ["one.cv.json": "{}", "two.cv.json": "[]"]
        let fixtures = try LaunchFixtures.parse([
            Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextSeed", Self.seed(files),
        ])
        #expect(fixtures.seed == files)
    }

    @Test("Every answer of the distribution is read, and one that is not an answer fails")
    func distribution() throws {
        for answer in DistributionAnswer.allCases {
            let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextDistribution", answer.rawValue])
            #expect(fixtures.distribution == answer)
        }
        #expect(throws: LaunchFixtures.Failure.unreadableDistribution) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextDistribution", "beta"])
        }
    }

    @Test("Every answer of the tips is read, and one that is not an answer fails")
    func tips() throws {
        for answer in LaunchFixtures.TipsAnswer.allCases {
            let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextTips", answer.rawValue])
            #expect(fixtures.tips == answer)
        }
        #expect(throws: LaunchFixtures.Failure.unreadableTips) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextTips", "free"])
        }
    }

    @Test("Every answer about writing a mail is read, needs no folder, and one that is not an answer fails")
    func mail() throws {
        for answer in LaunchFixtures.MailAnswer.allCases {
            let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextMail", answer.rawValue])
            #expect(fixtures.mail == answer)
            #expect(fixtures.storage == .device)
        }
        #expect(try LaunchFixtures.parse([Self.program]).mail == nil, "Without the argument the device answers")
        #expect(throws: LaunchFixtures.Failure.unreadableMail) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextMail", "outlook"])
        }
    }

    @Test("The given answer about writing a mail is the device's: the stand-in can, none cannot")
    @MainActor
    func givenMail() {
        #expect(GivenMail(answer: .standIn).canWriteMail())
        #expect(!GivenMail(answer: .none).canWriteMail())
    }

    @Test("The given tips answer as the store would")
    func givenTips() async throws {
        let offers = try await GivenTips(given: .offers).offers()
        #expect(offers.map(\.size) == TipSize.allCases)
        #expect(GivenTips(given: .offers).canPay)
        #expect(!GivenTips(given: .notAllowed).canPay)
        #expect(try await GivenTips(given: .noOffers).offers().isEmpty)
        await #expect(throws: TipFailure.unreachable) { try await GivenTips(given: .unreachable).offers() }
        await #expect(throws: TipFailure.failed) { try await GivenTips(given: .failed).offers() }
    }

    @Test("The given tips buy as the store would, and the answers about a purchase show the three offers")
    func givenPurchases() async throws {
        #expect(try await GivenTips(given: .offers).purchase(.small, in: .unknown) == .completed)
        #expect(try await GivenTips(given: .cancelled).purchase(.medium, in: .unknown) == .cancelled)
        #expect(try await GivenTips(given: .pending).purchase(.large, in: .unknown) == .pending)
        await #expect(throws: TipFailure.failed) { try await GivenTips(given: .purchaseFailed).purchase(.small, in: .unknown) }
        await #expect(throws: TipFailure.notAllowed) { try await GivenTips(given: .notAllowed).purchase(.small, in: .unknown) }
        await #expect(throws: TipFailure.unreachable) { try await GivenTips(given: .unreachable).purchase(.small, in: .unknown) }
        for answer in [LaunchFixtures.TipsAnswer.cancelled, .pending, .purchaseFailed] {
            #expect(try await GivenTips(given: answer).offers().map(\.size) == TipSize.allCases)
            #expect(GivenTips(given: answer).canPay)
        }
    }

    @Test("An unknown fixture argument is ignored and named in the unknown list")
    func unknownArgument() throws {
        let fixtures = try LaunchFixtures.parse([
            Self.program, "-PrestoCVNextTeleport", "-PrestoCVNextStorage", "a", "-AppleLanguages", "(en)",
        ])
        #expect(fixtures.unknownArguments == ["-PrestoCVNextTeleport"])
        #expect(fixtures.storage == .named("a"))
    }

    @Test("Two ways to choose the storage conflict")
    func conflictingStorage() {
        #expect(throws: LaunchFixtures.Failure.conflictingStorage) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextStorage", "a"])
        }
    }

    @Test("An argument that needs a value and ends the list fails with its name")
    func missingValue() {
        #expect(throws: LaunchFixtures.Failure.missingValue(argument: "-PrestoCVNextStorage")) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextStorage"])
        }
    }

    @Test("A folder name that could leave the folder is refused", arguments: ["", "..", "a/b", "a b", "../x"])
    func invalidName(_ name: String) {
        #expect(throws: LaunchFixtures.Failure.invalidFolderName) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextStorage", name])
        }
    }

    @Test("A seed that is not base 64 JSON, or names a file outside the CV files, is refused")
    func unreadableSeed() throws {
        #expect(throws: LaunchFixtures.Failure.unreadableSeed) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextSeed", "not base 64"])
        }
        #expect(throws: LaunchFixtures.Failure.unreadableSeed) {
            try LaunchFixtures.parse([
                Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextSeed", Self.seed(["../escape.cv.json": "{}"]),
            ])
        }
        #expect(throws: LaunchFixtures.Failure.unreadableSeed) {
            try LaunchFixtures.parse([
                Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextSeed", Self.seed(["notes.txt": "x"]),
            ])
        }
    }

    @Test("A seed needs a folder of its own: it never goes into the device storage")
    func seedWithoutFolder() throws {
        #expect(throws: LaunchFixtures.Failure.seedWithoutFolder) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextSeed", Self.seed(["a.cv.json": "{}"])])
        }
    }

    @Test("The legacy seed maps the released app's file names to content, and needs a folder of the fixture")
    func legacySeed() throws {
        let files = ["cv_0F6E2B7A-3C59-4D8E-A1B2-7C4D5E6F8091.json": "{}"]
        let fixtures = try LaunchFixtures.parse([
            Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextLegacySeed", Self.seed(files),
        ])
        #expect(fixtures.legacySeed == files)
        #expect(throws: LaunchFixtures.Failure.legacySeedWithoutFolder) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextLegacySeed", Self.seed(files)])
        }
        for refused in [try Self.seed(["a.cv.json": "{}"]), try Self.seed(["cv_../x.json": "{}"]), "not base 64"] {
            #expect(throws: LaunchFixtures.Failure.unreadableLegacySeed) {
                try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextLegacySeed", refused])
            }
        }
    }

    @Test("The argument without examples is read, with a folder of its own")
    func withoutSamples() throws {
        let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextNoSamples"])
        #expect(fixtures.withoutSamples)
    }

    @Test("The examples are taken away only with a folder of the fixture: never on the device storage")
    func samplesWithoutFolder() {
        #expect(throws: LaunchFixtures.Failure.samplesWithoutFolder) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextNoSamples"])
        }
    }

    @Test("The argument that fails the renames two at a time is read, with a folder of its own")
    func failsRenamesInPairs() throws {
        let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextFailRenamesInPairs"])
        #expect(fixtures.failsRenamesInPairs)
        #expect(!(try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage"])).failsRenamesInPairs)
    }

    @Test("The failing renames need a folder of the fixture: never on the device storage")
    func failuresWithoutFolder() {
        #expect(throws: LaunchFixtures.Failure.failuresWithoutFolder) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextFailRenamesInPairs"])
        }
    }

    @Test("The argument that opens a stand-in of the share sheet is read, and needs no folder: it writes nothing")
    func sharesWithStandIn() throws {
        let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextShareStandIn"])
        #expect(fixtures.sharesWithStandIn)
        #expect(fixtures.storage == .device)
        #expect(fixtures.unknownArguments.isEmpty)
        #expect(!(try LaunchFixtures.parse([Self.program])).sharesWithStandIn)
    }

    @Test("What the other window does to the open CV is read, with a folder of its own", arguments: LaunchFixtures.OtherWindow.allCases)
    func otherWindow(_ change: LaunchFixtures.OtherWindow) throws {
        let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextOtherWindow", change.rawValue])
        #expect(fixtures.otherWindow == change)
        #expect(try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage"]).otherWindow == nil)
    }

    @Test("A change of the other window that is none, or is missing, is a failure of the launch")
    func unreadableOtherWindow() {
        #expect(throws: LaunchFixtures.Failure.unreadableOtherWindow) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextOtherWindow", "elsewhere"])
        }
        #expect(throws: LaunchFixtures.Failure.missingValue(argument: "-PrestoCVNextOtherWindow")) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextOtherWindow"])
        }
    }

    @Test("The other window changes a CV only in a folder of the fixture: never on the device storage")
    func otherWindowWithoutFolder() {
        #expect(throws: LaunchFixtures.Failure.otherWindowWithoutFolder) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextOtherWindow", "conflict"])
        }
    }

    @Test("The count of failing writes is read, with a folder of its own")
    func failWrites() throws {
        #expect(try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextFailWrites", "2"]).writesToFail == 2)
        #expect(try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage"]).writesToFail == nil)
    }

    @Test("A count of failing writes that is no number, is negative, or is missing is a failure of the launch")
    func unreadableFailWrites() {
        for refused in ["many", "-1", "1.5", ""] {
            #expect(throws: LaunchFixtures.Failure.unreadableFailWrites) {
                try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextFailWrites", refused])
            }
        }
        #expect(throws: LaunchFixtures.Failure.missingValue(argument: "-PrestoCVNextFailWrites")) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextFailWrites"])
        }
    }

    @Test("Writes fail only in a folder of the fixture: never on the device storage")
    func failWritesWithoutFolder() {
        #expect(throws: LaunchFixtures.Failure.failWritesWithoutFolder) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextFailWrites", "1"])
        }
    }

    @Test("The autosave pause is read in whole seconds, and is the editors' own when none is given")
    func autosavePause() throws {
        let given = try LaunchFixtures.parse([Self.program, "-PrestoCVNextAutosavePause", "60"])
        #expect(given.autosavePauseSeconds == 60)
        #expect(given.autosavePause(.seconds(1)) == .seconds(60))
        let none = try LaunchFixtures.parse([Self.program])
        #expect(none.autosavePauseSeconds == nil)
        #expect(none.autosavePause(.seconds(1)) == .seconds(1))
    }

    @Test("A pause of the autosave that is no number, under one second, or missing is a failure of the launch")
    func unreadableAutosavePause() {
        for refused in ["long", "0", "-1", "1.5", ""] {
            #expect(throws: LaunchFixtures.Failure.unreadableAutosavePause) {
                try LaunchFixtures.parse([Self.program, "-PrestoCVNextAutosavePause", refused])
            }
        }
        #expect(throws: LaunchFixtures.Failure.missingValue(argument: "-PrestoCVNextAutosavePause")) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextAutosavePause"])
        }
    }

    @Test("The file a window is handed as if another app opened it, a PDF, LinkedIn's archive or a PDF with no text, is read, and needs no folder: it writes nothing")
    func openedFile() throws {
        let resources = URL(filePath: "/bundle/Resources", directoryHint: .isDirectory)
        let expected: [(LaunchFixtures.OpenedFile, String, String)] = [
            (.linkedin, "linkedin", "linkedin.pdf"), (.archive, "archive", "archive-linkedin.zip"),
            (.blank, "blank", "blank.pdf"),
        ]
        #expect(expected.map(\.0) == LaunchFixtures.OpenedFile.allCases)
        for (file, argument, name) in expected {
            let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextOpenedFile", argument])

            #expect(fixtures.openedFile == file)
            #expect(fixtures.storage == .device)
            #expect(fixtures.unknownArguments.isEmpty)
            #expect(fixtures.openedFileFixture(in: resources)?.file == resources.appendingPathComponent(name))
        }
        let plain = try LaunchFixtures.parse([Self.program])
        #expect(plain.openedFile == nil)
        #expect(plain.openedFileFixture(in: resources) == nil)
    }

    @Test("A PDF to open that is not in the corpus, or is missing, is a failure of the launch")
    func unreadableOpenedFile() {
        #expect(throws: LaunchFixtures.Failure.unreadableOpenedFile) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextOpenedFile", "../secret"])
        }
        #expect(throws: LaunchFixtures.Failure.missingValue(argument: "-PrestoCVNextOpenedFile")) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextOpenedFile"])
        }
    }

    @Test("The scan a stand-in of the camera hands over is read, and needs no folder: it writes nothing")
    func scanPages() async throws {
        let resources = URL(filePath: "/bundle/Resources", directoryHint: .isDirectory)
        let expected: [(LaunchFixtures.ScanPages, String, Int, CameraAccess)] = [
            (.europass, "it-giulia-europass", 1, .allowed), (.blank, "blank", 1, .allowed),
            (.blurred, "it-marco-blurred", 1, .allowed), (.eleven, "it-giulia-europass", 11, .allowed),
            (.denied, "it-giulia-europass", 1, .denied), (.restricted, "it-giulia-europass", 1, .restricted),
        ]
        #expect(expected.map(\.0) == LaunchFixtures.ScanPages.allCases)
        for (pages, name, count, access) in expected {
            let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextScanPages", pages.rawValue])
            #expect(fixtures.scanPages == pages)
            #expect(fixtures.storage == .device)
            #expect(fixtures.unknownArguments.isEmpty)
            let scan = try #require(fixtures.scanFixture(in: resources)?.pages as? CorpusScan)
            #expect(scan.file == resources.appendingPathComponent("\(name).pdf"), "\(pages)")
            #expect(scan.count == count, "\(pages)")
            let camera = fixtures.scanning(NoScanning())
            #expect(await camera.canScan, "\(pages)")
            #expect(await camera.cameraAccess() == access, "\(pages)")
        }
        let plain = try LaunchFixtures.parse([Self.program])
        #expect(plain.scanPages == nil && plain.scanFixture(in: resources) == nil)
        #expect(plain.scanning(NoScanning()) is NoScanning)
    }

    @Test("The ZIP a stand-in of the picker of LinkedIn's archive hands over is read, and needs no folder: it writes nothing")
    func pickedArchive() throws {
        let resources = URL(filePath: "/bundle/Resources", directoryHint: .isDirectory)
        let expected: [(LaunchFixtures.PickedArchive, String, String)] = [
            (.linkedin, "linkedin", "archive-linkedin.zip"), (.foreign, "foreign", "archive-foreign.zip"),
            (.damaged, "damaged", "archive-damaged.zip"),
        ]
        #expect(expected.map(\.0) == LaunchFixtures.PickedArchive.allCases)
        for (archive, argument, name) in expected {
            let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextArchive", argument])

            #expect(fixtures.pickedArchive == archive)
            #expect(fixtures.storage == .device)
            #expect(fixtures.unknownArguments.isEmpty)
            #expect(fixtures.archiveFixture(in: resources)?.file == resources.appendingPathComponent(name))
        }
        let plain = try LaunchFixtures.parse([Self.program])
        #expect(plain.pickedArchive == nil && plain.archiveFixture(in: resources) == nil)
    }

    @Test("An archive to choose that is not in the corpus, or is missing, is a failure of the launch")
    func unreadablePickedArchive() {
        #expect(throws: LaunchFixtures.Failure.unreadablePickedArchive) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextArchive", "../secret"])
        }
        #expect(throws: LaunchFixtures.Failure.unreadablePickedArchive) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextArchive", "archive-linkedin.zip"])
        }
        #expect(throws: LaunchFixtures.Failure.missingValue(argument: "-PrestoCVNextArchive")) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextArchive"])
        }
    }

    @Test("The trades of the coach's search are read, and need no folder: they write nothing")
    func trades() throws {
        for trades in LaunchFixtures.Trades.allCases {
            let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextTrades", trades.rawValue])

            #expect(fixtures.trades == trades)
            #expect(fixtures.storage == .device)
            #expect(fixtures.unknownArguments.isEmpty)
            let bank = try #require(fixtures.phraseBanks(NoPhraseBanks()) as? InventedPhraseBank)
            #expect(bank.isHeld == (trades == .held))
            #expect(bank.isEmpty == (trades == .empty))
            #expect(bank.isUnreadable == (trades == .unreadable))
        }
        let plain = try LaunchFixtures.parse([Self.program])
        #expect(plain.trades == nil && plain.phraseBanks(NoPhraseBanks()) is NoPhraseBanks)
    }

    @Test("Trades the fixture does not know, or missing ones, are a failure of the launch")
    func unreadableTrades() {
        #expect(throws: LaunchFixtures.Failure.unreadableTrades) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextTrades", "real"])
        }
        #expect(throws: LaunchFixtures.Failure.missingValue(argument: "-PrestoCVNextTrades")) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextTrades"])
        }
    }

    @Test("A scan that is not in the corpus, or is missing, is a failure of the launch")
    func unreadableScanPages() {
        #expect(throws: LaunchFixtures.Failure.unreadableScanPages) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextScanPages", "../secret"])
        }
        #expect(throws: LaunchFixtures.Failure.missingValue(argument: "-PrestoCVNextScanPages")) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextScanPages"])
        }
    }

    @Test("The invented ready lines are read, and need no folder; without them the app offers none", arguments: [
        InventedReadyLines.Bank.curated, .open, .both, .asks, .alone,
    ])
    func readyLines(_ bank: InventedReadyLines.Bank) async throws {
        let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextReadyLines", bank.rawValue])

        #expect(fixtures.readyLines == bank && fixtures.storage == .device && fixtures.unknownArguments.isEmpty)
        #expect((fixtures.readyLinesOffering() as? InventedReadyLines)?.bank == bank)
        #expect(try LaunchFixtures.parse([Self.program]).readyLinesOffering() == nil, "The phrase bank's are shown")
    }

    @Test("Every invented skill and phrase is offered, no phrase with the open ones, and the qualification comes first")
    func inventedReadyLines() async throws {
        let cv = CVID(UUID())
        func offered(_ bank: InventedReadyLines.Bank, _ told: [String: Bool] = [:]) async -> OfferedLines? {
            let offer = await InventedReadyLines(bank: bank).offer(for: cv, in: nil, qualifications: told)
            if case .lines(let lines) = offer { return lines }
            return nil
        }
        let curated = try #require(await offered(.curated)), open = try #require(await offered(.open))
        #expect(curated.skills.count == 8 && open.skills.count == 6)
        #expect(curated.examples.count { $0.place == .profile } == 4)
        #expect(curated.examples.count { $0.place == .duties } == 8)
        #expect(open.examples.isEmpty)
        #expect(await offered(.both)?.skills.count == 14)
        let token = InventedReadyLines.qualification
        #expect(await offered(.asks) == nil)
        #expect(await offered(.asks, [token: true])?.answered.first?.holds == true)
        #expect(await offered(.asks, [token: false])?.isCloseTrade == true)
        let alone = try #require(await offered(.alone, [token: false]))
        #expect(alone.skills.isEmpty && alone.examples.isEmpty && !alone.isCloseTrade && alone.answered.count == 1)
    }

    @Test("The proposed profile's argument composes it from invented answers; without it, from the person's")
    func proposedProfile() async throws {
        #expect(try LaunchFixtures.parse([Self.program]).profileComposing() == nil)
        let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextProposedProfile"])
        #expect(fixtures.inventsProfile && fixtures.storage == .device && fixtures.unknownArguments.isEmpty)
        let composing = try #require(fixtures.profileComposing())
        let cv = CV(id: CVID(UUID()), title: "Marta")
        let profile = try #require(await composing.composer(for: cv)?.profile(of: cv))
        #expect(profile.text == "5 anni di esperienza.")
        let choice = ProfileChoice(declined: ["a"], used: nil)
        try await composing.keep(choice, for: cv.id)
        #expect(await composing.composer(for: cv)?.choice == choice)
    }

    @Test("The corrections' argument, or a test's store, gives invented answers for the model's")
    func corrections() async throws {
        let plain = try LaunchFixtures.parse([Self.program]), given = InventedCorrections()
        #expect(!plain.inventsCorrections)
        let fixtures = try LaunchFixtures.parse([Self.program, "-PrestoCVNextCorrections"])
        #expect(fixtures.inventsCorrections && fixtures.storage == .device && fixtures.unknownArguments.isEmpty)
        #expect(fixtures.corrector(FoundationModelsCorrector()) is InventedCorrections)
        #expect(fixtures.dictionary(SystemSpellChecker()) is InventedCorrections)
        #expect(plain.corrector(FoundationModelsCorrector()) is FoundationModelsCorrector)
        #expect(plain.dictionary(SystemSpellChecker()) is SystemSpellChecker)
        let ofATest = try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage"])
        #expect(ofATest.corrector(FoundationModelsCorrector()) is InventedCorrections, "No test runs the model")
        let correct = CorrectOwnWords(
            corrector: given, dictionary: given, limit: .seconds(20), clock: ContinuousClock(), logger: SilentLogger())
        let written = "preparo gli ordini con il lettore di codici perche sono precisa"
        let outcome = try await correct.correct(CorrectionRequest(text: written, language: .italian), isEndMeant: false)
        #expect(outcome == .proposal("Preparo gli ordini con il lettore di codici perché sono precisa."))
    }

    @Test("Ready lines that are not in the list of the fixture are a failure of the launch")
    func unreadableReadyLines() {
        #expect(throws: LaunchFixtures.Failure.unreadableReadyLines) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextReadyLines", "real"])
        }
        #expect(throws: LaunchFixtures.Failure.missingValue(argument: "-PrestoCVNextReadyLines")) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextReadyLines"])
        }
    }

    @Test("The CV to start in is read by its identity")
    func startingCV() throws {
        let identity = UUID()
        let fixtures = try LaunchFixtures.parse(
            [Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextStartInCV", identity.uuidString]
        )

        #expect(fixtures.startingCV == identity)
        #expect(fixtures.unknownArguments.isEmpty)
        #expect(fixtures.startingCVFixture()?.cv == CVReference(identity: identity))
        let plain = try LaunchFixtures.parse([Self.program])
        #expect(plain.startingCV == nil)
        #expect(plain.startingCVFixture() == nil)
    }

    @Test("A CV to start in that is no identity is a failure of the launch", arguments: ["", "first", "1234"])
    func unreadableStartingCV(_ value: String) {
        #expect(throws: LaunchFixtures.Failure.unreadableStartingCV) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextStartInCV", value])
        }
    }

    @Test("A CV of the device's own store is never started in: the argument needs a folder")
    func startingCVWithoutFolder() {
        #expect(throws: LaunchFixtures.Failure.startingCVWithoutFolder) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextStartInCV", UUID().uuidString])
        }
    }

    @Test("The text to put on the clipboard is read from base 64, and needs no folder: it writes no file")
    func pasteboard() throws {
        let text = "Ada Lovelace\nAnalyst at Example Engines"
        let fixtures = try LaunchFixtures.parse(
            [Self.program, "-PrestoCVNextPasteboard", Data(text.utf8).base64EncodedString()]
        )

        #expect(fixtures.pasteboardText == text)
        #expect(fixtures.storage == .device)
        #expect(fixtures.unknownArguments.isEmpty)
        #expect(fixtures.pasteboardFixture()?.text == text)
        let plain = try LaunchFixtures.parse([Self.program])
        #expect(plain.pasteboardText == nil)
        #expect(plain.pasteboardFixture() == nil)
    }

    @Test("A text for the clipboard that is not base 64, not UTF-8, empty or missing is a failure of the launch",
          arguments: ["%%%", Data([0xFF, 0xFE]).base64EncodedString(), ""])
    func unreadablePasteboard(_ value: String) {
        #expect(throws: LaunchFixtures.Failure.unreadablePasteboard) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextPasteboard", value])
        }
    }

    @Test("The argument of the clipboard without its text is a failure of the launch")
    func pasteboardWithoutText() {
        #expect(throws: LaunchFixtures.Failure.missingValue(argument: "-PrestoCVNextPasteboard")) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextPasteboard"])
        }
    }

    @Test("The trace runs argument is read, and it needs a folder of the fixture: never the device's own")
    func traceRuns() throws {
        #expect(try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextTraceRuns"]).storesTraceRuns)
        #expect(!(try LaunchFixtures.parse([Self.program, "-PrestoCVNextEmptyStorage"]).storesTraceRuns))
        #expect(throws: LaunchFixtures.Failure.traceRunsWithoutFolder) {
            try LaunchFixtures.parse([Self.program, "-PrestoCVNextTraceRuns"])
        }
    }

    @Test("The invented runs are stored in the trace folder of the fixture, one file or more for each of the two")
    func inventedRuns() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("TraceRuns-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        var fixtures = LaunchFixtures()
        fixtures.storage = .named("unused")
        fixtures.storesTraceRuns = true
        let paths = AppPaths(root: base.appendingPathComponent("Root", isDirectory: true), temporary: base.appendingPathComponent("Temp", isDirectory: true))

        await fixtures.seedTrace(into: paths)

        let files = try FileManager.default.contentsOfDirectory(atPath: paths.trace.path)
        #expect(files.count >= 2, "The files of two runs: \(files)")
    }

    @Test("Without the argument, or on the device storage, nothing is stored")
    func noInventedRuns() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("TraceRuns-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let paths = AppPaths(root: base.appendingPathComponent("Root", isDirectory: true), temporary: base.appendingPathComponent("Temp", isDirectory: true))
        var withoutArgument = LaunchFixtures()
        withoutArgument.storage = .named("unused")
        var onDevice = LaunchFixtures()
        onDevice.storesTraceRuns = true

        await withoutArgument.seedTrace(into: paths)
        await onDevice.seedTrace(into: paths)

        #expect(!FileManager.default.fileExists(atPath: paths.trace.path))
    }

    // MARK: Where the fixtures put the files

    private static let device = AppPaths(
        root: URL(filePath: "/support/PrestoCVNext", directoryHint: .isDirectory),
        temporary: URL(filePath: "/tmp/t", directoryHint: .isDirectory)
    )
    private static let fresh = UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID()

    @Test("The device storage keeps the paths of the device")
    func deviceStorage() {
        #expect(LaunchFixtures().paths(device: Self.device, fresh: Self.fresh) == Self.device)
    }

    @Test("A named storage is a folder of that name under the temporary folder, the same on every launch")
    func namedPaths() {
        var fixtures = LaunchFixtures()
        fixtures.storage = .named("relaunch-1")
        let paths = fixtures.paths(device: Self.device, fresh: UUID())
        #expect(paths.root.path == "/tmp/t/PrestoCVNextFixture-relaunch-1")
        #expect(paths.temporary == Self.device.temporary)
    }

    @Test("The empty storage is a new folder of its own on each launch")
    func emptyPaths() {
        var fixtures = LaunchFixtures()
        fixtures.storage = .empty
        #expect(fixtures.paths(device: Self.device, fresh: Self.fresh).root.path
            == "/tmp/t/PrestoCVNextFixture-00000000-0000-0000-0000-000000000001")
    }

    @Test("Each fixture storage keeps its copies to share in its own folder, which another one's launch leaves alone")
    func sharesOfTheirOwn() {
        let paths = ["one", "two"].map { name in
            var fixtures = LaunchFixtures()
            fixtures.storage = .named(name)
            return fixtures.paths(device: Self.device, fresh: Self.fresh)
        }
        for path in paths {
            for share in [path.traceShare, path.exportShare, path.supportShare] {
                #expect(share.path.hasPrefix(path.root.path + "/"))
            }
        }
        #expect(paths[0].shares != paths[1].shares)
        #expect(Self.device.shares == Self.device.temporary)
    }

    @Test("The examples come from the bundle, or without examples from a folder of the fixture that nothing makes")
    func samplesFolder() throws {
        let bundled = URL(filePath: "/app/Samples", directoryHint: .isDirectory)
        var fixtures = LaunchFixtures()
        fixtures.storage = .named("no-samples")
        let paths = fixtures.paths(device: Self.device, fresh: Self.fresh)
        #expect(fixtures.samples(bundled: bundled, paths: paths) == bundled)

        fixtures.withoutSamples = true

        #expect(fixtures.samples(bundled: bundled, paths: paths).path == "/tmp/t/PrestoCVNextFixture-no-samples/Samples")
    }

    @Test("The legacy store is the device's, or for a fixture folder one in it, so a fixture never reads the released app's")
    func legacyStoreFolder() {
        let device = URL(filePath: "/support/PrestoCV/CVs", directoryHint: .isDirectory)
        var fixtures = LaunchFixtures()
        #expect(fixtures.legacyStore(device: device, paths: Self.device) == device)

        fixtures.storage = .named("legacy")
        let paths = fixtures.paths(device: Self.device, fresh: Self.fresh)

        #expect(fixtures.legacyStore(device: device, paths: paths).path == "/tmp/t/PrestoCVNextFixture-legacy/Legacy")
    }

    @Test("The leftovers to remove are the device's, or for a fixture folder ones in it, so a fixture never removes the released app's")
    func legacyLeftoversFolder() {
        let device = LegacyLeftoverPaths(applicationSupport: URL(filePath: "/support", directoryHint: .isDirectory))
        var fixtures = LaunchFixtures()
        #expect(fixtures.legacyLeftovers(device: device, paths: Self.device) == device)

        fixtures.storage = .named("legacy")
        let paths = fixtures.paths(device: Self.device, fresh: Self.fresh)
        let leftovers = fixtures.legacyLeftovers(device: device, paths: paths)

        let base = "/tmp/t/PrestoCVNextFixture-legacy/LegacySupport"
        #expect(leftovers.templates.path == base + "/PrestoCV/Templates")
        #expect(leftovers.templateCache.path == base + "/TemplateCache")
        #expect(leftovers.exportPreferences.path == base + "/PrestoCV/export-preferences.json")
    }

    @Test("The seed is written as files in the store folder, which it makes")
    func writesTheSeed() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("Seed-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: base) }
        var fixtures = LaunchFixtures()
        fixtures.seed = ["a.cv.json": "first", "b.cv.json": "second"]

        try fixtures.writeSeed(into: base.appendingPathComponent("Store", isDirectory: true))

        #expect(try String(contentsOf: base.appendingPathComponent("Store/a.cv.json"), encoding: .utf8) == "first")
        #expect(try String(contentsOf: base.appendingPathComponent("Store/b.cv.json"), encoding: .utf8) == "second")
    }

    @Test("A seed that cannot be written fails with a typed error")
    func seedUnwritable() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("Seed-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let file = base.appendingPathComponent("file")
        try Data("x".utf8).write(to: file)
        var fixtures = LaunchFixtures()
        fixtures.seed = ["a.cv.json": "x"]

        #expect(throws: LaunchFixtures.Failure.seedUnwritable) {
            try fixtures.writeSeed(into: file.appendingPathComponent("Store", isDirectory: true))
        }
    }

    // MARK: A fixture folder that is a link

    private static func unique() -> String { "Linked-\(UUID().uuidString)" }

    private static func target() throws -> URL {
        let target = FileManager.default.temporaryDirectory.appendingPathComponent("LinkTarget-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        return target
    }

    private static func entries(_ folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path)
    }

    private static func arguments(storage name: String) throws -> [String] {
        [program, "-PrestoCVNextStorage", name, "-PrestoCVNextSeed", try seed(["planted.cv.json": "{}"])]
    }

    @MainActor
    @Test("Arguments that contradict each other fail the launch", .printsForReal)
    func contradictingArgumentsFailTheLaunch() async {
        let state = await Composition.launch(
            arguments: [Self.program, "-PrestoCVNextEmptyStorage", "-PrestoCVNextStorage", Self.unique()],
            settlement: TraceSettlement(),
            backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning())

        guard case .failed(.launchFixturesRejected) = state else {
            Issue.record("expected the launch refused for its fixtures, got \(state)")
            return
        }
    }

    @MainActor
    @Test("A seed that cannot be written fails the launch", .printsForReal)
    func unwrittenSeedFailsTheLaunch() async throws {
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)")
        let store = root.appendingPathComponent("Store")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("a file in the folder's place".utf8).write(to: store)

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name), settlement: TraceSettlement(),
            backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning())

        guard case .failed(.launchFixturesRejected) = state else {
            Issue.record("expected the launch refused for its fixtures, got \(state)")
            return
        }
        #expect(try Data(contentsOf: store) == Data("a file in the folder's place".utf8))
    }

    @MainActor
    @Test(
        "A fixture folder that cannot be read fails the launch", .printsForReal,
        .enabled(if: geteuid() != 0, "the superuser reads every folder"))
    func unreadableFixtureFolderFailsTheLaunch() async throws {
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: root.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
            try? FileManager.default.removeItem(at: root)
        }

        // The refusal itself: without it the seed's write would fail in the same folder,
        // and the launch with the same code.
        let device = AppPaths(root: Self.device.root, temporary: FileManager.default.temporaryDirectory)
        let fixtures = try LaunchFixtures.parse(try Self.arguments(storage: name))
        #expect(throws: LaunchFixtures.Failure.unsafeFolder) {
            try fixtures.check(fixtures.paths(device: device, fresh: Self.fresh))
        }

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name), settlement: TraceSettlement(),
            backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning())

        guard case .failed(.launchFixturesRejected) = state else {
            Issue.record("expected the launch refused for its fixtures, got \(state)")
            return
        }
    }

    @MainActor
    @Test("A fixture folder that is a link to another folder fails the launch, and nothing is written there", .printsForReal)
    func linkedRoot() async throws {
        let target = try Self.target()
        let name = Self.unique()
        let link = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        defer {
            try? FileManager.default.removeItem(at: link)
            try? FileManager.default.removeItem(at: target)
        }

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name), settlement: TraceSettlement(), backgroundTime: NoBackgroundTime(),
            mail: NoMail(), scanning: NoScanning()
        )

        guard case .failed(.launchFixturesRejected) = state else {
            Issue.record("expected failed, got \(state)")
            return
        }
        #expect(try Self.entries(target).isEmpty, "Nothing was made or written through the link")
    }

    @MainActor
    @Test("A store folder inside the fixture folder that is a link fails the launch, and nothing is written there", .printsForReal)
    func linkedStore() async throws {
        let target = try Self.target()
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("Store"), withDestinationURL: target)
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: target)
        }

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name), settlement: TraceSettlement(), backgroundTime: NoBackgroundTime(),
            mail: NoMail(), scanning: NoScanning()
        )

        guard case .failed(.launchFixturesRejected) = state else {
            Issue.record("expected failed, got \(state)")
            return
        }
        #expect(try Self.entries(target).isEmpty, "Nothing was written through the link")
    }

    @MainActor
    @Test("A design or legacy folder inside the fixture folder that is a link fails the launch, and nothing is written there", .printsForReal, arguments: ["Designs", "Legacy"])
    func linkedFolder(_ folder: String) async throws {
        let target = try Self.target()
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent(folder), withDestinationURL: target)
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: target)
        }

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name), settlement: TraceSettlement(), backgroundTime: NoBackgroundTime(),
            mail: NoMail(), scanning: NoScanning()
        )

        guard case .failed(.launchFixturesRejected) = state else {
            Issue.record("expected failed, got \(state)")
            return
        }
        #expect(try Self.entries(target).isEmpty, "Nothing was written through the link")
    }

    /// Apple only, like the other composition tests: the launch fixtures are compiled in Debug builds of the app.
    @MainActor
    @Test("The released app's folder inside the fixture's Application Support that is a link fails the launch, and nothing is removed there", .printsForReal)
    func linkedLegacyAppFolder() async throws {
        let target = try Self.target()
        try Data("mine".utf8).write(to: target.appendingPathComponent("export-preferences.json"))
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        let support = root.appendingPathComponent("LegacySupport", isDirectory: true)
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: support.appendingPathComponent("PrestoCV"), withDestinationURL: target)
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: target)
        }

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name), settlement: TraceSettlement(), backgroundTime: NoBackgroundTime(),
            mail: NoMail(), scanning: NoScanning()
        )

        guard case .failed(.launchFixturesRejected) = state else {
            Issue.record("expected failed, got \(state)")
            return
        }
        #expect(try Self.entries(target) == ["export-preferences.json"], "Nothing was removed through the link")
    }

    @MainActor
    @Test("A fixture folder that is a link, on a launch that may not record, leaves the traces of the folder it leads to alone", .printsForReal)
    func linkedRootOnAClosedLaunch() async throws {
        let target = try Self.target()
        let traces = target.appendingPathComponent("Diagnostics", isDirectory: true)
        try FileManager.default.createDirectory(at: traces, withIntermediateDirectories: true)
        let marker = traces.appendingPathComponent("marker")
        try Data("kept".utf8).write(to: marker)
        let name = Self.unique()
        let link = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        defer {
            try? FileManager.default.removeItem(at: link)
            try? FileManager.default.removeItem(at: target)
        }

        let state = await Composition.launch(
            arguments: [Self.program, "-PrestoCVNextStorage", name, "-PrestoCVNextDistribution", "production"],
            settlement: TraceSettlement(), backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning()
        )

        guard case .failed(.launchFixturesRejected) = state else {
            Issue.record("expected failed, got \(state)")
            return
        }
        #expect(FileManager.default.fileExists(atPath: marker.path), "No trace is purged through a folder the check refused")
    }

    @MainActor
    @Test("The invented runs of a launch with an open gate are listed, and a closed gate has purged them once the launch is ready", .printsForReal, arguments: [("sandbox", 2), ("production", 0)])
    func inventedRunsAndTheGate(answer: String, listed: Int) async throws {
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let state = await Composition.launch(
            arguments: [Self.program, "-PrestoCVNextStorage", name, "-PrestoCVNextTraceRuns", "-PrestoCVNextDistribution", answer],
            settlement: TraceSettlement(), backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning()
        )

        guard case .ready(let composition) = state else {
            Issue.record("expected ready, got \(state)")
            return
        }
        #expect(await composition.traceAccess.reader.runs().count == listed, "Read before anything waits for the trace")
    }

    @MainActor
    @Test("A fixture folder that is a plain folder still launches with its seed", .printsForReal)
    func plainFolderLaunches() async throws {
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name), settlement: TraceSettlement(), backgroundTime: NoBackgroundTime(),
            mail: NoMail(), scanning: NoScanning()
        )

        guard case .ready(let composition) = state else {
            Issue.record("expected ready, got \(state)")
            return
        }
        let store = try Self.entries(root.appendingPathComponent("Store")).filter { $0 != ".lock" }
        #expect(store == ["planted.cv.json"], "The seed, beside the lock the import of the legacy store takes")
        #expect(composition.legacyImport == .ran(LegacyImportReport()), "The fixture folder has no legacy store: a run with nothing")
        #expect(!composition.sharesWithStandIn, "Only the argument opens the stand-in of the share sheet")
        #expect(composition.openedFile == nil, "Only the argument hands a window a PDF")
        #expect(composition.archiveFixture == nil, "Only the argument puts a stand-in in place of the picker of the archive")
        #expect(composition.pasteboardFixture == nil, "Only the argument puts a text on the clipboard")
    }

    @MainActor
    @Test(
        "A launch with a legacy seed imports it from the fixture's legacy folder, and a launch without it writes none",
        .printsForReal
    )
    func legacySeedLaunches() async throws {
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let id = "0F6E2B7A-3C59-4D8E-A1B2-7C4D5E6F8091"
        let file = #"{"id":"\#(id)","updatedAt":"2026-10-02T00:00:00Z","look":{"palette":"ocean"}}"#
        let seeded = [Self.program, "-PrestoCVNextStorage", name]

        let first = await Composition.launch(
            arguments: seeded + ["-PrestoCVNextLegacySeed", try Self.seed(["cv_\(id).json": file])],
            settlement: TraceSettlement(), backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning()
        )
        try FileManager.default.removeItem(at: root.appendingPathComponent("Legacy/cv_\(id).json"))
        let again = await Composition.launch(arguments: seeded, settlement: TraceSettlement(), backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning())

        guard case .ready(let composition) = first, case .ran(let report) = composition.legacyImport else {
            Issue.record("expected an import that ran, got \(first)")
            return
        }
        #expect(Array(report.drops.values) == [[.look]], "The released app's file was read, with its loss")
        #expect(try Self.entries(root.appendingPathComponent("Legacy")).isEmpty, "A launch without the seed writes it no more")
        guard case .ready = again else {
            Issue.record("expected ready, got \(again)")
            return
        }
    }

    @MainActor
    @Test("A launch with the argument of the stand-in gives a composition whose shares open the stand-in", .printsForReal)
    func launchSharesWithStandIn() async throws {
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name) + ["-PrestoCVNextShareStandIn"], settlement: TraceSettlement(),
            backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning()
        )

        guard case .ready(let composition) = state else {
            Issue.record("expected ready, got \(state)")
            return
        }
        #expect(composition.sharesWithStandIn)
    }

    @MainActor
    @Test("A launch with the argument of the PDF to open gives a composition that hands a window that PDF of the bundle", .printsForReal)
    func launchHandsAnOpenedFile() async throws {
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name) + ["-PrestoCVNextOpenedFile", "linkedin"], settlement: TraceSettlement(),
            backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning()
        )

        guard case .ready(let composition) = state else {
            Issue.record("expected ready, got \(state)")
            return
        }
        let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        #expect(composition.openedFile?.file == resources.appendingPathComponent("linkedin.pdf"))
    }

    @MainActor
    @Test("A launch with the argument of the archive to choose gives a composition whose stand-in of the picker hands over that ZIP of the bundle", .printsForReal)
    func launchHandsAnArchiveToChoose() async throws {
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name) + ["-PrestoCVNextArchive", "foreign"], settlement: TraceSettlement(),
            backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning()
        )

        guard case .ready(let composition) = state else {
            Issue.record("expected ready, got \(state)")
            return
        }
        let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        #expect(composition.archiveFixture?.file == resources.appendingPathComponent("archive-foreign.zip"))
        #expect(composition.openedFile == nil)
    }

    @MainActor
    @Test("A launch with the scan fixture offers the scan, and its stand-in hands over the corpus scan", .printsForReal)
    func launchOffersTheScanOfTheFixture() async throws {
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let scanning = await Composition.launch(
            arguments: try Self.arguments(storage: name) + ["-PrestoCVNextScanPages", "eleven"], settlement: TraceSettlement(),
            backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning()
        )
        let plain = await Composition.launch(
            arguments: try Self.arguments(storage: name), settlement: TraceSettlement(), backgroundTime: NoBackgroundTime(),
            mail: NoMail(), scanning: NoScanning()
        )

        guard case .ready(let composition) = scanning, case .ready(let without) = plain else {
            Issue.record("expected ready, got \(scanning) and \(plain)")
            return
        }
        let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        let scan = try #require(composition.scanFixture?.pages as? CorpusScan)
        #expect(scan.file == resources.appendingPathComponent("it-giulia-europass.pdf") && scan.count == 11)
        #expect(composition.screens.makeImport(support: supportStub).canScan)
        #expect(without.scanFixture == nil)
        #expect(!without.screens.makeImport(support: supportStub).canScan, "The device's camera, which the launch was given, scans nothing")
    }

    @MainActor
    @Test("A launch with the argument of the clipboard gives a composition that puts that text on it", .printsForReal)
    func launchPutsATextOnTheClipboard() async throws {
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let text = "Ada Lovelace\nAnalyst at Example Engines"
        let copied = ["-PrestoCVNextPasteboard", Data(text.utf8).base64EncodedString()]

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name) + copied, settlement: TraceSettlement(),
            backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning()
        )

        guard case .ready(let composition) = state else {
            Issue.record("expected ready, got \(state)")
            return
        }
        #expect(composition.pasteboardFixture?.text == text)
        #expect(composition.startingCVFixture == nil)
    }

    @MainActor
    @Test("A launch with the CV to start in gives a composition whose shell opens that CV", .printsForReal)
    func launchStartsInACV() async throws {
        let name = Self.unique()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PrestoCVNextFixture-\(name)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let identity = UUID()

        let state = await Composition.launch(
            arguments: try Self.arguments(storage: name) + ["-PrestoCVNextStartInCV", identity.uuidString],
            settlement: TraceSettlement(), backgroundTime: NoBackgroundTime(), mail: NoMail(), scanning: NoScanning()
        )

        guard case .ready(let composition) = state else {
            Issue.record("expected ready, got \(state)")
            return
        }
        #expect(composition.startingCVFixture?.cv == CVReference(identity: identity))
    }
}
#endif
