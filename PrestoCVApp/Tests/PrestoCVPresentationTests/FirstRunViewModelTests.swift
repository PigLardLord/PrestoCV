import Foundation
import Testing
import PrestoCVApplication
import PrestoCVDomain
@testable import PrestoCVPresentation

@MainActor
@Suite("First run")
struct FirstRunViewModelTests {

    private func samples(_ world: Browsing, _ titles: [String]) {
        let cvs = titles.map { CV(id: world.editing.ids.next(), title: $0, personal: PersonalDetails(fullName: "Example Person")) }
        world.browsing.sampleList.withLock { $0 = cvs }
    }

    /// The examples the entries hold, nil when they hold none.
    private func examples(_ firstRun: FirstRunViewModel) -> [ExampleChoice]? {
        for entry in firstRun.entries { if case .examples(let examples) = entry { return examples } }
        return nil
    }

    @Test("a store with nothing at all is a first run")
    func emptyStoreIsFirstRun() async {
        let world = Browsing()
        let firstRun = world.firstRun()
        #expect(firstRun.state == .loading)

        await firstRun.load()

        #expect(firstRun.state == .firstRun)
    }

    @Test("a store that holds only a file with an issue is not a first run")
    func storeWithIssueOnlyIsNotFirstRun() async {
        let world = Browsing()
        world.browsing.issues.withLock { $0 = [.unreadable(file: "one.json")] }
        let firstRun = world.firstRun()

        await firstRun.load()

        #expect(firstRun.state == .returning)
    }

    @Test("the examples come from samples(), each an example choice, and are read once")
    func samplesBecomeExampleChoices() async {
        let world = Browsing()
        samples(world, ["Nurse", "Electrician"])
        let firstRun = world.firstRun()

        await firstRun.load()
        await firstRun.load()

        #expect(examples(firstRun)?.map(\.title) == ["Nurse", "Electrician"])
        #expect(world.browsing.sampleCalls.withLock { $0 } == 1)
        #expect(firstRun.entries == [.coach, .importCV, .examples(examples(firstRun) ?? []), .blank])
    }

    @Test("an example gives an unsaved draft under a new identity, and nothing is stored")
    func exampleGivesUnsavedDraft() async throws {
        let world = Browsing()
        samples(world, ["Nurse"])
        let firstRun = world.firstRun()
        await firstRun.load()
        let sample = try #require(world.browsing.sampleList.withLock { $0.first })
        let example = try #require(examples(firstRun)?.first)

        let destination = firstRun.start(.example(example))

        guard case .draft(let draft) = destination else { Issue.record("expected a draft"); return }
        #expect(draft.cv.id != sample.id)
        #expect(draft.cv.revision == 0)
        #expect(draft.cv.title == "Nurse")
        #expect(try await world.editing.store.list().cvs.isEmpty)
    }

    @Test("blank gives an unsaved draft with a new identity each time")
    func blankGivesUnsavedDraftWithNewId() async throws {
        let world = Browsing()
        let firstRun = world.firstRun()
        await firstRun.load()

        guard case .draft(let one) = firstRun.start(.blank), case .draft(let two) = firstRun.start(.blank) else {
            Issue.record("expected drafts"); return
        }

        #expect(one.cv.id != two.cv.id)
        #expect(one.cv.revision == 0)
        #expect(try await world.editing.store.list().cvs.isEmpty)
    }

    @Test("when the examples cannot be read, blank and import are still offered, with the reason as a code")
    func noSamplesStillOffersBlankAndImport() async {
        let world = Browsing()
        world.browsing.samplesError.withLock { $0 = .unavailable }
        let firstRun = world.firstRun()

        await firstRun.load()

        #expect(firstRun.entries == [.coach, .importCV, .examplesIssue(.unavailable), .blank])
        #expect(firstRun.state == .firstRun)
    }

    @Test("import is a code the screen turns into the import flow: nothing is imported or stored here")
    func importIsAChoiceCodeNotAnAction() async throws {
        let world = Browsing()
        let firstRun = world.firstRun()
        await firstRun.load()

        let destination = firstRun.start(.importCV)

        guard case .importCV = destination else { Issue.record("expected the import"); return }
        #expect(try await world.editing.store.list().cvs.isEmpty)
    }

    @Test("the coach leads, then the import, then the examples as one entry in their order, then blank")
    func coachLeadsThenImportExamplesAndBlank() async throws {
        let world = Browsing()
        samples(world, ["Nurse", "Electrician"])
        let firstRun = world.firstRun()
        await firstRun.load()

        let examples = try #require(examples(firstRun))
        #expect(examples.map(\.title) == ["Nurse", "Electrician"])
        #expect(firstRun.entries == [.coach, .importCV, .examples(examples), .blank])
    }

    @Test("where the camera scans, the scan comes right after the import, then the examples, then blank")
    func scanFollowsTheImport() async throws {
        let world = Browsing()
        samples(world, ["Nurse", "Electrician"])
        let firstRun = world.firstRun(offersScan: true)
        await firstRun.load()

        let examples = try #require(examples(firstRun))
        #expect(firstRun.entries == [.coach, .importCV, .scan, .examples(examples), .blank])
    }

    @Test("the scan stays right after the import when the examples are missing or cannot be read")
    func scanFollowsTheImportWithoutExamples() async {
        let empty = Browsing()
        let failed = Browsing()
        failed.browsing.samplesError.withLock { $0 = .unavailable }
        let withoutExamples = empty.firstRun(offersScan: true)
        let withIssue = failed.firstRun(offersScan: true)

        await withoutExamples.load()
        await withIssue.load()

        #expect(withoutExamples.entries == [.coach, .importCV, .scan, .blank])
        #expect(withIssue.entries == [.coach, .importCV, .scan, .examplesIssue(.unavailable), .blank])
    }

    @Test("where no camera scans, there is no scan among the ways to start")
    func noScanWithoutACamera() async {
        let world = Browsing()
        let firstRun = world.firstRun(offersScan: false)
        await firstRun.load()

        #expect(!firstRun.entries.contains(.scan))
        #expect(firstRun.entries == [.coach, .importCV, .blank])
    }

    @Test("without the import there is no scan either: the scan goes through the import")
    func noScanWithoutTheImport() async {
        let world = Browsing()
        let firstRun = world.firstRun(offersImport: false, offersScan: true)
        await firstRun.load()

        #expect(firstRun.entries == [.coach, .blank])
    }

    @Test("scan is a code the screen turns into the import with its camera: nothing is scanned or stored here")
    func scanIsAChoiceCodeNotAnAction() async throws {
        let world = Browsing()
        let firstRun = world.firstRun(offersScan: true)
        await firstRun.load()

        let destination = firstRun.start(.scan)

        guard case .scan = destination else {
            Issue.record("expected the scan, got \(String(describing: destination))")
            return
        }
        #expect(try await world.editing.store.list().cvs.isEmpty)
    }

    @Test("without the import offered, the examples follow the coach and blank is last")
    func noImportWhenNotOffered() async throws {
        let world = Browsing()
        samples(world, ["Nurse", "Electrician"])
        let firstRun = world.firstRun(offersImport: false)
        await firstRun.load()

        let examples = try #require(examples(firstRun))
        #expect(firstRun.entries == [.coach, .examples(examples), .blank])
    }

    @Test("without the import and without examples, the coach and blank stand beside the reason")
    func noImportNoExamples() async {
        let world = Browsing()
        world.browsing.samplesError.withLock { $0 = .unavailable }
        let firstRun = world.firstRun(offersImport: false)
        await firstRun.load()

        #expect(firstRun.entries == [.coach, .examplesIssue(.unavailable), .blank])
    }

    @Test("examples that failed to read say so where their entry would be")
    func failedExamplesShowTheirIssue() async {
        let world = Browsing()
        world.browsing.samplesError.withLock { $0 = .tooLarge }
        let firstRun = world.firstRun()
        await firstRun.load()

        #expect(firstRun.entries == [.coach, .importCV, .examplesIssue(.failed), .blank])
    }

    @Test("an empty read of the examples leaves no entry and no issue")
    func emptyExamplesLeaveNoEntry() async {
        let world = Browsing()
        let firstRun = world.firstRun()
        await firstRun.load()

        #expect(firstRun.entries == [.coach, .importCV, .blank])
        #expect(world.firstRun(offersImport: false).entries == [.coach, .blank])
    }

    @Test("a failed read followed by a successful one replaces the issue by the examples entry")
    func laterReadReplacesTheIssue() async throws {
        let world = Browsing()
        samples(world, ["Nurse"])
        world.browsing.samplesError.withLock { $0 = .unavailable }
        let firstRun = world.firstRun()
        await firstRun.load()
        #expect(firstRun.entries == [.coach, .importCV, .examplesIssue(.unavailable), .blank])

        world.browsing.samplesError.withLock { $0 = nil }
        await firstRun.load()

        let examples = try #require(examples(firstRun))
        #expect(examples.map(\.title) == ["Nurse"])
        #expect(firstRun.entries == [.coach, .importCV, .examples(examples), .blank])
    }

    @Test("every entry has its own identity")
    func entriesHaveDistinctIds() async {
        let world = Browsing()
        samples(world, ["Nurse"])
        let firstRun = world.firstRun(offersScan: true)
        await firstRun.load()

        #expect(firstRun.entries.count == 5)
        #expect(Set(firstRun.entries.map(\.id)).count == firstRun.entries.count)
        #expect(StartEntry.examplesIssue(.failed).id != StartEntry.examples([]).id)
    }

    @Test("an example carries its own summary, as its title, to tell two examples apart")
    func exampleChoiceCarriesItsSummary() async {
        let world = Browsing()
        let summaries = ["Cares for patients on a busy ward.", "Wires homes and small offices."]
        let cvs = zip(["Nurse", "Electrician"], summaries).map { title, summary in
            CV(id: world.editing.ids.next(), title: title, personal: PersonalDetails(fullName: "Example Person", summary: summary))
        }
        world.browsing.sampleList.withLock { $0 = cvs }
        let firstRun = world.firstRun()

        await firstRun.load()

        #expect(examples(firstRun)?.map(\.summary) == summaries)
    }

    @Test("blank is always the last entry")
    func blankIsListedLast() async {
        let world = Browsing()
        samples(world, ["Nurse", "Electrician"])
        let firstRun = world.firstRun()
        await firstRun.load()

        #expect(firstRun.entries.last == .blank)
        #expect(firstRun.entries.count == 4)
    }

    @Test("each way to start is a row of its kind, in the order of the entries: coach, import, scan, examples, blank")
    func theRowsComeInTheirOrder() async {
        let world = Browsing()
        samples(world, ["Nurse"])
        let firstRun = world.firstRun(offersScan: true)
        await firstRun.load()

        #expect(firstRun.entries.map(\.row) == [.coach, .importCV, .scan, .examples, .blank])
    }

    @Test("where no camera scans, no row is the scan")
    func noScanRowWithoutACamera() async {
        let world = Browsing()
        samples(world, ["Nurse"])
        let firstRun = world.firstRun(offersScan: false)
        await firstRun.load()

        #expect(firstRun.entries.compactMap(\.row) == [.coach, .importCV, .examples, .blank])
    }

    @Test("the reason the examples are missing stays a line: it is no row")
    func theExamplesIssueIsNoRow() async {
        let world = Browsing()
        world.browsing.samplesError.withLock { $0 = .unavailable }
        let firstRun = world.firstRun(offersScan: true)
        await firstRun.load()

        #expect(firstRun.entries.map(\.row) == [.coach, .importCV, .scan, nil, .blank])
        #expect(StartEntry.examplesIssue(.failed).row == nil)
    }

    @Test("a cancelled load is no failure")
    func cancelledLoadIsNoFailure() async {
        let world = Browsing()
        world.browsing.onboardingError.withLock { $0 = .unavailable }
        let firstRun = world.firstRun()

        let loading = Task { await firstRun.load() }
        loading.cancel()
        await loading.value

        #expect(firstRun.state != .failed)
    }

    // MARK: The lead of an example

    /// An example with this summary.
    private func example(_ summary: String) -> ExampleChoice {
        ExampleChoice(title: "Nurse", summary: summary, id: CVID(UUID(uuidString: "00000000-0000-0000-0000-000000000695")!))
    }

    @Test("an example's row shows the first sentence of its summary, which tells two examples apart")
    func theLeadIsTheFirstSentence() {
        #expect(example("Ward nurse with 10+ years of night shifts. Trained new staff. Led audits.").lead == "Ward nurse with 10+ years of night shifts.")
    }

    @Test("a summary of one sentence, or one without a full stop, is its own lead, without the spaces around it")
    func aSummaryOfOneSentenceIsItsLead() {
        #expect(example("  Electrician on building sites.\n").lead == "Electrician on building sites.")
        #expect(example("Electrician, 5 years").lead == "Electrician, 5 years")
        #expect(example("").lead == "")
    }

    @Test("a full stop inside a number or a name ends no sentence, and a question or an exclamation ends one")
    func onlyASentenceEndEndsTheLead() {
        #expect(example("Rated 4.5 by clients.example.com users. More.").lead == "Rated 4.5 by clients.example.com users.")
        #expect(example("Need a welder? Ten years on ships.").lead == "Need a welder?")
        #expect(example("Builder!\nTwenty sites.").lead == "Builder!")
    }

    @Test("the full stop of an abbreviation ends no sentence, and a word in capitals still ends one")
    func anAbbreviationEndsNoSentence() {
        #expect(example("Sr. site foreman, ten years. Twenty sites.").lead == "Sr. site foreman, ten years.")
        #expect(example("Ing. civile, cantieri stradali. Dieci anni.").lead == "Ing. civile, cantieri stradali.")
        #expect(example("Welder, e.g. on ships and rigs. More.").lead == "Welder, e.g. on ships and rigs.")
        #expect(example("Maurer, z. B. im Hochbau. Mehr.").lead == "Maurer, z. B. im Hochbau.")
        #expect(example("Nurse in the UK. Night shifts.").lead == "Nurse in the UK.")
        #expect(example("Electrician in Rome. Ten years.").lead == "Electrician in Rome.")
    }

    @Test("a full stop before a small letter ends no sentence, so a small abbreviation such as etc. ends one only before a capital")
    func aSmallLetterContinuesTheSentence() {
        #expect(example("Experienced in welding, fitting, etc. on ships. Available now.").lead == "Experienced in welding, fitting, etc. on ships.")
        #expect(example("Saldatura, carpenteria ecc. in cantiere. Disponibile subito.").lead == "Saldatura, carpenteria ecc. in cantiere.")
        #expect(example("Welding, fitting, etc. Available now.").lead == "Welding, fitting, etc.")
    }
}
