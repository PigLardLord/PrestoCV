import PrestoCVDomain
import Testing
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

private let pack = "preparo pacchi", cutOff = "Mi piace lavorare con"

@MainActor
@Suite("#993 · the card, the menu and the page of the corrections")
struct CorrectionsPageTests {
    /// A blank CV with `summary` in its profile, whose corrections were looked for.
    private func corrections(
        on summary: String, _ correcting: CorrectingFake = .surface
    ) async -> CorrectionsViewModel {
        let editor = Editing().editor(.blank)
        await editor.load()
        editor.content.summary = summary
        let corrections = CorrectionsViewModel(
            editor: editor, correcting: correcting, languages: [], languageDetector: LanguageDetectorStub())
        await corrections.load()
        return corrections
    }

    @Test("the card says the corrections, and the sentences cut off apart; with nothing there is none")
    func card() {
        func card(_ corrections: Int, _ cutOffs: Int) -> CorrectionsCard? {
            CorrectionsCard(CorrectionCounts(corrections: corrections, cutOffs: cutOffs))
        }
        #expect(card(2, 1) == .both(corrections: 2, cutOffs: 1) && card(2, 0) == .corrections(2))
        #expect(card(0, 1) == .cutOffs(1) && card(0, 0) == nil)
    }

    @Test("the X takes the card away and the menu still leads to the page; so does it once everything is decided")
    func menu() async throws {
        let closed = await corrections(on: pack)
        #expect(closed.card == .corrections(1) && closed.isInTheMenu)
        closed.closeCard()
        #expect(closed.card == nil && closed.isInTheMenu)
        await closed.keep(try #require(closed.items.first))
        closed.open()
        #expect(closed.isInTheMenu && closed.content == .cards(saysAllDecided: true))
    }

    @Test("a decision of this visit stays on its card, and the page does not say that all is decided over it")
    func decidedHere() async throws {
        let page = await corrections(on: pack)
        page.open()
        await page.use(try #require(page.items.first))
        #expect(page.status == .allDecided && page.content == .cards(saysAllDecided: false) && page.card == nil)
    }

    @Test("a problem is on the card of the action, and on no other")
    func problem() async throws {
        let page = await corrections(on: pack)
        let item = try #require(page.items.first)
        page.editor.content.summary = "altro testo"
        await page.use(item)
        #expect(page.problem == .textChanged && page.problem(on: item) == .textChanged)
        page.editor.content.summary = cutOff
        #expect(page.problem(on: try #require(page.items.first)) == .textChanged, "the text now at the same place")
        page.startVisit()
        #expect(page.problem(on: item) == nil)
    }

    @Test("with nothing to propose there is no card and no way in the menu")
    func nothing() async {
        let page = await corrections(on: "tutto bene")
        #expect(page.card == nil && !page.isInTheMenu && page.content == .nothing)
    }

    @Test("with no model a sentence cut off still has its card, and a correction has none")
    func noModel() async {
        let missing = CorrectingFake([pack: .unavailable])
        let page = await corrections(on: pack, missing)
        #expect(page.card == nil && !page.isInTheMenu && page.content == .nothing)
        #expect(await corrections(on: cutOff, missing).card == .cutOffs(1))
    }

    @Test("the page explains the corrections where there is one, decided too, and not over cut-off sentences alone")
    func explainsCorrections() async throws {
        let sentence = await corrections(on: cutOff)
        #expect(sentence.items.map(\.standing) == [.cutOff] && !sentence.explainsCorrections)
        await sentence.leaveAsItIs(try #require(sentence.items.first))
        #expect(!sentence.explainsCorrections, "decided here")
        sentence.open()
        #expect(sentence.alreadyDecided.count == 1 && !sentence.explainsCorrections, "decided before")

        let page = await corrections(on: pack)
        #expect(page.explainsCorrections)
        await page.use(try #require(page.items.first))
        #expect(page.explainsCorrections, "decided here")
        page.open()
        #expect(page.alreadyDecided.count == 1 && page.explainsCorrections, "decided before")
    }

    @Test("while the first text is looked at, the page waits, and the bar says so")
    func checking() async {
        let correcting = CorrectingFake.surface
        await correcting.gate.close()
        let editor = Editing().editor(.blank)
        await editor.load()
        editor.content.summary = pack
        let page = CorrectionsViewModel(
            editor: editor, correcting: correcting, languages: [], languageDetector: LanguageDetectorStub())
        let loading = Task { await page.load() }
        await waitUntil("the first text") { await correcting.gate.waiting == 1 }
        #expect(page.content == .checking && page.status == .checking && page.card == nil && !page.isInTheMenu)
        await correcting.gate.open()
        await loading.value
        #expect(page.content == .cards(saysAllDecided: false))
    }

    @Test("the bar says how the save goes, then what is left to decide")
    func bar() async {
        let page = await corrections(on: pack)
        await page.editor.saveNow()
        #expect(page.barLine == .status(.toDecide(1)))
        page.editor.content.summary = "altro"
        #expect(page.barLine == .saving(page.editor.saveStatus) && page.editor.saveStatus != .saved)
    }

    @Test("the texts are looked at when a page comes or goes, never while the person types")
    func occasion() async {
        let page = await corrections(on: pack)
        let before = page.occasion
        page.editor.content.summary = "preparo i pacchi"
        #expect(page.occasion == before)
        page.open()
        #expect(page.occasion != before && page.editor.pages == [.corrections])
        page.editor.openReadyLines()
        #expect(page.editor.pages == [.readyLines])
        page.editor.openCorrections()
        page.editor.pagesChanged(to: [])
        #expect(page.editor.pages.isEmpty && page.occasion == before)
    }

    @Test("the texts are looked at again when the CV's language changes, and not when it keeps the one used")
    func occasionOfTheLanguage() async {
        let page = await corrections(on: pack)
        await page.editor.saveNow()
        let before = page.occasion
        await page.editor.keepFoundLanguage("it")
        #expect(page.editor.held?.language == DocumentLanguage("it") && page.occasion == before)
        await page.editor.setDocumentLanguage("en")
        #expect(page.occasion != before)
    }

    @Test("a CV made by hand has its card once the export finds its language")
    func foundLanguage() async {
        let page = await corrections(on: pack, CorrectingFake(
            [pack: .proposal(CorrectingFake.correction("Preparo pacchi"))], hasMarket: false))
        await page.editor.saveNow()
        let before = page.occasion
        #expect(page.card == nil)
        await page.editor.keepFoundLanguage("it")
        #expect(page.occasion != before)
        await page.load()
        #expect(page.card == .corrections(1))
    }

    @Test("Review on the corrections' row closes the sheet and opens their page; they go with the editor")
    func review() async throws {
        let world = Editing()
        let shell = world.shell(correcting: .surface)
        #expect(shell.corrections == nil && shell.exportNotice.isEmpty)
        _ = shell.open(.blank)
        let editor = try #require(shell.editor), corrections = try #require(shell.corrections)
        await editor.load()
        editor.content.summary = pack
        await corrections.load()
        let counts = CorrectionCounts(corrections: 1, cutOffs: 0)
        #expect(shell.exportNotice == [.corrections(counts)])
        shell.openExport()
        #expect(shell.exportSheet != nil)
        shell.review(.corrections(counts))
        #expect(shell.exportSheet == nil && editor.pages == [.corrections])
        #expect(shell.exportNotice.isEmpty, "Beside their own page, the CV's page does not send there")
        await editor.saveNow()
        _ = shell.deselect()
        #expect(shell.corrections == nil)
    }
}
