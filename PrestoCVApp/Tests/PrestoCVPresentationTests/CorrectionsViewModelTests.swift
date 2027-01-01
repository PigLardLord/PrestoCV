import Foundation
import Synchronization
import Testing
import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// Corrects with the answers it was given, by text; a text it does not know has nothing to correct. A text that ends
/// with "con" is cut off.
final class CorrectingFake: OwnTextCorrecting {
    private let answers: Mutex<[String: CorrectionAnswer]>
    private let received = Mutex<[String]>([])
    private let first = Mutex<CorrectionAnswer?>(nil)
    private let running = Mutex((now: 0, most: 0))
    let gate = Gate()
    /// A model that answers though it was cancelled.
    let answersLate: Bool
    /// Whether a CV that says no language has the market's.
    private let hasMarket: Bool

    init(_ answers: [String: CorrectionAnswer] = [:], answersLate: Bool = false,
         hasMarket: Bool = true) {
        self.hasMarket = hasMarket
        self.answers = Mutex(answers)
        self.answersLate = answersLate
    }

    /// Every text asked for, with the language after a text not in Italian and "!" after one whose end is meant.
    var asked: [String] { received.withLock { $0 } }
    var mostAtOnce: Int { running.withLock { $0.most } }

    /// The answer to the text asked for first, whatever `answers` says since.
    func givesFirst(_ answer: CorrectionAnswer) { first.withLock { $0 = answer } }

    func answers(_ text: String, _ answer: CorrectionAnswer) { answers.withLock { $0[text] = answer } }

    func isCutOff(_ text: String, in language: DocumentLanguage?) -> Bool { text.hasSuffix(" con") }

    /// The market's is Italian, and Polish has no corrections.
    func correctionLanguage(for language: DocumentLanguage?) -> DocumentLanguage? {
        language?.tag == "pl" ? nil : language ?? (hasMarket ? DocumentLanguage("it") : nil)
    }

    func correction(
        of text: String, in language: DocumentLanguage?, isEndMeant: Bool
    ) async throws(CancellationError) -> CorrectionAnswer {
        let tag = language?.tag ?? "it"
        received.withLock { $0.append(text + (tag == "it" ? "" : " [\(tag)]") + (isEndMeant ? "!" : "")) }
        running.withLock { $0 = ($0.now + 1, max($0.most, $0.now + 1)) }
        defer { running.withLock { $0.now -= 1 } }
        await gate.pass()
        if Task.isCancelled, !answersLate { throw CancellationError() }
        let once = first.withLock { answer in
            defer { answer = nil }
            return answer
        }
        return once ?? answers.withLock { $0[text] } ?? .nothing
    }

    func correction(from written: String, to proposal: String) async -> TextCorrection { Self.correction(proposal) }

    /// Corrects "preparo pacchi" alone.
    static var surface: CorrectingFake {
        CorrectingFake(["preparo pacchi": .proposal(correction("Preparo pacchi"))])
    }

    /// `text` with its first word as the changed one.
    static func correction(_ text: String) -> TextCorrection {
        let end = text.firstIndex(of: " ") ?? text.endIndex
        let first = WordChange(kinds: [.capital(String(text[..<end]))], marks: [text.startIndex..<end])
        return TextCorrection(text: text, changes: [first])
    }
}

private let orders = "preparo gli ordini", ordersRight = "Preparo gli ordini."
private let trucks = "scaricavo i camion", trucksRight = "Scaricavo i camion."
private let profile = "Mi piace lavorare con"

/// Luca's CV, just made by the coach: a cut-off profile, one job with two answers and one study.
@MainActor
private struct CorrectionsPage {
    let world: Editing
    let correcting: CorrectingFake
    /// Tells the language of the CV's words.
    let words: LanguageDetectorStub
    let stored: CV
    let editor: EditorViewModel
    let page: CorrectionsViewModel

    init(_ world: Editing = Editing(), summary: String = profile, certifications: [Certification] = [],
         loads: Bool = true, words: LanguageDetectorStub = LanguageDetectorStub(),
         correcting: CorrectingFake = CorrectingFake([
             orders: .proposal(CorrectingFake.correction(ordersRight)),
             trucks: .proposal(CorrectingFake.correction(trucksRight)),
         ])) async throws {
        self.world = world
        self.correcting = correcting
        self.words = words
        stored = try await world.editing.store.create(
            CV(id: world.editing.ids.next(), title: "Magazzino",
               personal: PersonalDetails(fullName: "luca ferri", summary: summary),
               sections: CVSections(
                   experiences: [Experience(role: "magaziniere", company: "Logistica Po",
                                            description: orders + "\n" + trucks)],
                   education: [Education(degree: "Diploma", school: "Valdarda", description: "stage")],
                   certifications: certifications)))
        editor = await world.editor(on: stored)
        page = CorrectionsViewModel(editor: editor, correcting: correcting, languages: SheetWorld.offered,
                                    languageDetector: words)
        if loads { await page.load() }
    }

    /// The card to decide whose text is `written`, the last one of them.
    func item(_ written: String) throws -> CorrectionItem {
        try #require(page.items.last { $0.written == written })
    }

    func before(_ written: String) throws -> CorrectionItem {
        try #require(page.alreadyDecided.first { $0.written == written })
    }

    var work: String { editor.content.experiences[0].description }

    /// Opens the field on the card whose text is `written` and types `words` in place of what it has.
    func type(_ words: String, on written: String) throws {
        page.startEditing(try item(written))
        page.editing?.words = words
    }

    /// Goes back to the form and opens the page again.
    func leaveAndOpen() {
        editor.pagesChanged(to: [])
        page.open()
    }

    /// The card the screen shows the open field on; nil when the field is on none.
    var fieldCard: CorrectionItem? {
        (page.items + page.alreadyDecided).first { $0.id == page.editing?.item.id }
    }

    func inStore() async throws -> CV { try await world.editing.inStore(stored.id) }

    /// The decisions of the CV as the form shows it.
    var decisions: [TextDecision] { editor.shownCV?.draft?.decisions ?? [] }
}

private extension CorrectionItem {
    var decision: CorrectionDecision? {
        if case .decided(let decision) = standing { decision } else { nil }
    }
}

@MainActor
@Suite("#993 · the corrections beside a CV")
struct CorrectionsViewModelTests {
    // MARK: What is shown

    @Test("the sentence cut off comes first, then the corrections in the order of the CV, counted apart and together")
    func cards() async throws {
        let page = try await CorrectionsPage()
        #expect(page.page.items.map(\.written) == [profile, orders, trucks])
        #expect(page.page.items.map(\.place)
            == [.summary] + Array(repeating: .entry(.experiences, .text("Logistica Po")), count: 2))
        #expect(page.page.items.map(\.standing)
            == [.cutOff, .proposed(CorrectingFake.correction(ordersRight)),
                .proposed(CorrectingFake.correction(trucksRight))])
        #expect(page.page.counts == CorrectionCounts(corrections: 2, cutOffs: 1))
        #expect(page.page.status == .toDecide(3) && page.page.alreadyDecided.isEmpty)
        #expect(page.correcting.asked == [orders, trucks, "stage"] && page.correcting.mostAtOnce == 1)
        #expect(page.editor.shownCV == page.stored, "nothing changes by itself")
    }

    @Test("a sentence cut off at the end of the CV comes before the corrections too")
    func cutOffsFirst() async throws {
        let page = try await CorrectionsPage(summary: "")
        page.editor.content.education[0].description = "stage con"
        #expect(page.page.items.map(\.written) == ["stage con", orders, trucks])
    }

    @Test("while texts are still looked at the page explains the corrections, so that the first moves no card")
    func explainsWhileLooking() async throws {
        let shown = try await CorrectionsPage(loads: false, correcting: CorrectingFake())
        let page = shown.page
        await shown.correcting.gate.close()
        let loading = Task { await page.load() }
        await waitUntil("the first text") { await shown.correcting.gate.waiting == 1 }
        #expect(page.items.map(\.standing) == [.cutOff] && page.explainsCorrections)
        await shown.correcting.gate.open()
        await loading.value
        #expect(!page.explainsCorrections, "nothing was found")
    }

    @Test("the look that a decision starts does not bring back what the page explains over sentences cut off alone")
    func explainsNothingAfterADecision() async throws {
        let shown = try await CorrectionsPage(correcting: CorrectingFake())
        let page = shown.page
        #expect(!page.explainsCorrections)
        await shown.correcting.gate.close()
        let deciding = Task { await page.leaveAsItIs(try shown.item(profile)) }
        await waitUntil("the text looked at") { await shown.correcting.gate.waiting == 1 }
        #expect(!page.explainsCorrections)
        await shown.correcting.gate.open()
        try await deciding.value
        #expect(!page.explainsCorrections, "nothing was found")
    }

    @Test("with no model the page does not explain the corrections again at each look, until the model answers")
    func explainsNothingWithNoModel() async throws {
        let correcting = CorrectingFake([orders: .unavailable])
        let shown = try await CorrectionsPage(loads: false, correcting: correcting)
        let page = shown.page
        page.editor.content.experiences[0].description = orders
        await page.load()
        #expect(!page.explainsCorrections)
        await correcting.gate.close()
        correcting.answers(orders, .proposal(CorrectingFake.correction(ordersRight)))
        let loading = Task { await page.load() }
        await waitUntil("the second look") { await correcting.gate.waiting == 1 }
        #expect(!page.explainsCorrections)
        await correcting.gate.open()
        await loading.value
        #expect(page.explainsCorrections, "the model is ready now")
    }

    @Test("with no model the sentence cut off stands alone, and one text is asked for each time the page appears")
    func noModel() async throws {
        let page = try await CorrectionsPage(correcting: CorrectingFake([orders: .unavailable]))
        #expect(page.page.counts == CorrectionCounts(corrections: 0, cutOffs: 1))
        #expect(page.correcting.asked == [orders])
        page.correcting.answers(orders, .proposal(CorrectingFake.correction(ordersRight)))
        await page.page.load()
        #expect(page.page.counts == CorrectionCounts(corrections: 1, cutOffs: 1), "the model is ready now")
    }

    @Test("with nothing to correct the page has no card, and a text that failed is not asked again")
    func nothing() async throws {
        let page = try await CorrectionsPage(summary: "", correcting: CorrectingFake([orders: .failed]))
        await page.page.load()
        #expect(page.page.items.isEmpty && page.page.status == .nothing && page.page.counts.toDecide == 0)
        #expect(page.correcting.asked == [orders, trucks, "stage"])
    }

    // MARK: Asking

    @Test("leaving while a text is asked for stops the asking, and coming back goes on from that text")
    func cancelled() async throws {
        let page = try await CorrectionsPage(summary: "", loads: false)
        await page.correcting.gate.close()
        let first = Task { await page.page.load() }
        await waitUntil("the first text") { await page.correcting.gate.waiting == 1 }
        #expect(page.page.status == .checking)
        first.cancel()
        await waitUntil("the asking to stop") { page.page.status == .nothing }
        let second = Task { await page.page.load() }
        await waitUntil("the second asking") { page.page.status == .checking }
        await settle()
        #expect(page.correcting.asked == [orders], "the model still has the first text")
        await page.correcting.gate.open()
        await first.value
        await second.value
        #expect(page.correcting.asked == [orders, orders, trucks, "stage"] && page.correcting.mostAtOnce == 1)
        #expect(page.page.items.count == 2)
    }

    @Test("an answer that comes after the person left ends nothing of the asking begun since")
    func lateAnswer() async throws {
        let page = try await CorrectionsPage(summary: "", loads: false,
                                  correcting: CorrectingFake([orders: .unavailable], answersLate: true))
        await page.correcting.gate.close()
        let first = Task { await page.page.load() }
        await waitUntil("the first text") { await page.correcting.gate.waiting == 1 }
        first.cancel()
        await waitUntil("the asking to stop") { page.page.status == .nothing }
        let second = Task { await page.page.load() }
        await waitUntil("the second asking") { page.page.status == .checking }
        await page.correcting.gate.releaseAll()
        await waitUntil("the text asked for again") { page.correcting.asked.count == 2 }
        #expect(page.page.status == .checking)
        await page.correcting.gate.open()
        await first.value
        await second.value
        #expect(page.correcting.asked == [orders, orders] && page.correcting.mostAtOnce == 1)
    }

    @Test("a second screen that asks shares the asking of the first, and keeps it when the first one leaves")
    func twoCallers() async throws {
        let page = try await CorrectionsPage(summary: "", loads: false)
        await page.correcting.gate.close()
        let first = Task { await page.page.load() }
        await waitUntil("the first text") { await page.correcting.gate.waiting == 1 }
        let second = Task { await page.page.load() }
        await settle()
        first.cancel()
        await settle()
        await page.correcting.gate.open()
        await second.value
        #expect(page.correcting.asked == [orders, trucks, "stage"] && page.page.counts.corrections == 2)
    }

    @Test("a text changed in the editor while its correction is made has none, and is asked for as it is now")
    func editedMeanwhile() async throws {
        let page = try await CorrectionsPage(summary: "", loads: false)
        await page.correcting.gate.close()
        let loading = Task { await page.page.load() }
        await waitUntil("the first text") { await page.correcting.gate.waiting == 1 }
        page.editor.content.experiences[0].description = "Preparo pacchi\n" + trucks
        await page.correcting.gate.open()
        await loading.value
        #expect(page.page.items.map(\.written) == [trucks])
        #expect(page.correcting.asked == [orders, "Preparo pacchi", trucks, "stage"])
    }

    @Test("a CV whose language changes is asked for in the new one")
    func language() async throws {
        let page = try await CorrectionsPage(summary: "")
        await page.editor.setDocumentLanguage("en")
        await page.page.load()
        #expect(page.correcting.asked.suffix(3) == [orders + " [en]", trucks + " [en]", "stage [en]"])
        await page.editor.setDocumentLanguage("pl")
        await page.page.load()
        #expect(page.correcting.asked.count == 6 && page.page.status == .nothing, "Polish has no corrections")
    }

    @Test("a CV that keeps the language found in its words when it is exported keeps its corrections")
    func foundLanguage() async throws {
        let page = try await CorrectionsPage(summary: "")
        await page.editor.keepFoundLanguage("it")
        #expect(page.editor.held?.language == DocumentLanguage("it") && page.page.counts.corrections == 2)
        #expect(page.editor.exportSnapshot()?.corrections.corrections == 2)
        await page.page.load()
        #expect(page.correcting.asked.count == 3)
    }

    /// Two texts to correct, for a CV whose words alone tell its language.
    private static func withNoMarket() -> CorrectingFake {
        CorrectingFake([orders: .proposal(CorrectingFake.correction(ordersRight)),
                        trucks: .proposal(CorrectingFake.correction(trucksRight))], hasMarket: false)
    }

    @Test("a CV started blank, that keeps no language, is corrected in the one of its words and still keeps none")
    func languageOfTheWords() async throws {
        let words = LanguageDetectorStub()
        words.answers(DocumentLanguage("it"))
        let page = try await CorrectionsPage(loads: false, words: words, correcting: Self.withNoMarket())
        let occasion = page.page.occasion
        await page.page.load()
        #expect(page.page.occasion == occasion, "a language just read does not start the reading again")
        #expect(page.page.counts == CorrectionCounts(corrections: 2, cutOffs: 1))
        #expect(page.editor.exportSnapshot()?.corrections == page.page.counts, "the export says the same")
        #expect(page.editor.held?.language == nil, "only the export fixes the language of the titles")
        #expect(words.asked == [SheetWorld.offered.map(\.language)])
    }

    @Test("words that tell no language are not corrected, and are read again the next time the texts are looked at")
    func wordsThatTellLater() async throws {
        let words = LanguageDetectorStub()
        let page = try await CorrectionsPage(summary: "", words: words, correcting: Self.withNoMarket())
        #expect(page.page.status == .nothing && page.correcting.asked.isEmpty)
        words.answers(DocumentLanguage("en"))
        await page.page.load()
        #expect(page.correcting.asked == [orders + " [en]", trucks + " [en]", "stage [en]"])
        words.answers(DocumentLanguage("it"))
        await page.page.load()
        #expect(page.correcting.asked.suffix(3) == [orders, trucks, "stage"], "words written since may tell another")
    }

    @Test("words that no longer tell a language have no corrections")
    func wordsThatTellNoMore() async throws {
        let words = LanguageDetectorStub()
        words.answers(DocumentLanguage("it"))
        let page = try await CorrectionsPage(summary: "", words: words, correcting: Self.withNoMarket())
        #expect(page.page.counts.corrections == 2)
        words.answers(nil)
        await page.page.load()
        #expect(page.page.counts.corrections == 0)
    }

    @Test("the language a CV keeps is the one of its corrections, whatever its words tell")
    func keptLanguageWins() async throws {
        let words = LanguageDetectorStub()
        words.answers(DocumentLanguage("it"))
        let page = try await CorrectionsPage(summary: "", loads: false, words: words, correcting: Self.withNoMarket())
        await page.editor.setDocumentLanguage("en")
        await page.page.load()
        #expect(page.correcting.asked == [orders + " [en]", trucks + " [en]", "stage [en]"] && words.asked.isEmpty)
    }

    @Test("a CV that keeps the language its words told asks nothing again")
    func keptOnceExported() async throws {
        let words = LanguageDetectorStub()
        words.answers(DocumentLanguage("it"))
        let page = try await CorrectionsPage(summary: "", words: words, correcting: Self.withNoMarket())
        await page.editor.keepFoundLanguage("it")
        await page.page.load()
        #expect(page.correcting.asked.count == 3 && page.page.counts.corrections == 2)
    }

    @Test("a CV whose language changes says that it looks at the texts until they are read in the new one")
    func unreadInTheNewLanguage() async throws {
        let page = try await CorrectionsPage(summary: "", correcting: CorrectingFake())
        #expect(page.page.status == .nothing)
        await page.editor.setDocumentLanguage("en")
        #expect(page.page.status == .checking && page.page.content == .checking)
        await page.page.load()
        #expect(page.page.status == .nothing && page.correcting.asked.last == "stage [en]")
    }

    @Test("a language changed and changed back while a text is read ends as read, with nothing left to look at")
    func changedBackWhileReading() async throws {
        let page = try await CorrectionsPage(summary: "", correcting: CorrectingFake())
        #expect(page.page.status == .nothing)
        await page.correcting.gate.close()
        await page.editor.setDocumentLanguage("en")
        let english = Task { await page.page.load() }
        await waitUntil("the English text") { await page.correcting.gate.waiting == 1 }
        await page.editor.setDocumentLanguage("it")
        let italian = Task { await page.page.load() }
        await settle()
        english.cancel()
        await settle()
        await page.correcting.gate.open()
        await english.value
        await italian.value
        #expect(page.correcting.asked == [orders, trucks, "stage", orders + " [en]"])
        #expect(page.page.status == .nothing && page.page.content != .checking)
    }

    @Test("an answer in the old language that comes after the change is on no card, and ends nothing of the new asking",
          arguments: [CorrectionAnswer.proposal(CorrectingFake.correction(ordersRight)), .unavailable])
    func lateInTheOldLanguage(answer: CorrectionAnswer) async throws {
        let page = try await CorrectionsPage(summary: "", loads: false, correcting: CorrectingFake([orders: answer]))
        await page.correcting.gate.close()
        let first = Task { await page.page.load() }
        await waitUntil("the first text") { await page.correcting.gate.waiting == 1 }
        await page.editor.setDocumentLanguage("en")
        let second = Task { await page.page.load() }
        await settle()
        page.correcting.answers(orders, .nothing)
        page.correcting.answers(trucks, .proposal(CorrectingFake.correction(trucksRight)))
        page.correcting.givesFirst(answer)
        await page.correcting.gate.open()
        await first.value
        await second.value
        #expect(page.correcting.asked == [orders, orders + " [en]", trucks + " [en]", "stage [en]"])
        #expect(page.page.items.map(\.written) == [trucks])
    }

    // MARK: Deciding

    @Test("a correction used goes in the form and in the store, the card stays in its place, and the focus moves on")
    func use() async throws {
        let page = try await CorrectionsPage()
        await page.page.use(try page.item(orders))
        #expect(page.work == ordersRight + "\n" + trucks)
        #expect(page.page.items.map(\.written) == [profile, orders, trucks])
        #expect(page.page.items[1].decision == CorrectionDecision(kind: .used, text: ordersRight, action: .undo))
        #expect(page.page.status == .toDecide(2) && page.page.focus == .item(page.page.items[2].id))
        await page.editor.saveNow()
        let stored = try await page.inStore()
        #expect(stored.sections.experiences[0].description == ordersRight + "\n" + trucks)
        #expect(stored.draft?.decisions.map(\.written) == [orders])
        await page.page.undo(page.page.items[1])
        #expect(page.work == orders + "\n" + trucks && page.page.status == .toDecide(3))
        #expect(page.page.focus == .item(try page.item(orders).id) && page.decisions.isEmpty)
        await page.editor.saveNow()
        #expect(try await page.inStore().draft == nil)
    }

    @Test("a text kept stays as it was written, and is proposed again only when this is undone")
    func keep() async throws {
        let page = try await CorrectionsPage()
        await page.page.keep(try page.item(orders))
        #expect(page.work == orders + "\n" + trucks)
        #expect(try page.item(orders).decision == CorrectionDecision(kind: .kept, text: orders, action: .undo))
        await page.page.load()
        #expect(page.page.counts.corrections == 1)
        await page.page.undo(try page.item(orders))
        #expect(page.page.counts.corrections == 2 && page.decisions.isEmpty)
    }

    @Test("a correction changed first is used as the person wrote it; blank words are not, and closing changes nothing")
    func edit() async throws {
        let page = try await CorrectionsPage()
        page.page.startEditing(try page.item(orders))
        #expect(page.page.editing?.words == ordersRight && page.page.editing?.isCompleting == false)
        page.page.editing?.words = "  "
        #expect(page.page.editing?.canBeUsed == false)
        await page.page.useEdited()
        page.page.stopEditing()
        #expect(page.page.editing == nil && page.decisions.isEmpty)
        page.page.startEditing(try page.item(orders))
        page.page.editing?.words = "Preparo ordini."
        await page.page.useEdited()
        #expect(page.work == "Preparo ordini.\n" + trucks && page.page.editing == nil)
        #expect(try page.item(orders).decision?.kind == .edited)
        await page.page.undo(try page.item(orders))
        #expect(page.work == orders + "\n" + trucks)
    }

    @Test("a place typed at the start of a correction stays, on the card, at the next visit and in the store")
    func editWithANumber() async throws {
        let page = try await CorrectionsPage(), words = "3. Platz al concorso"
        page.page.startEditing(try page.item(orders))
        page.page.editing?.words = words
        await page.page.useEdited()
        #expect(page.work == words + "\n" + trucks && page.page.problem == nil)
        #expect(try page.item(orders).decision == CorrectionDecision(kind: .edited, text: words, action: .undo))
        #expect(page.editor.exportSnapshot()?.corrections.corrections == 1, "only the other text waits")
        await page.editor.saveNow()
        #expect(try await page.inStore().draft?.decisions.map(\.text) == [words])
        page.page.startVisit()
        let before = try page.before(orders)
        #expect(before.decision?.text == words)
        await page.page.review(before)
        page.page.startEditing(try page.before(orders))
        #expect(page.page.editing?.words == words)
    }

    @Test("a sentence completed can be corrected on a card of its own, and its end can be taken back")
    func complete() async throws {
        let page = try await CorrectionsPage()
        let whole = profile + " gli altri"
        page.correcting.answers(whole, .proposal(CorrectingFake.correction(whole + ".")))
        let cutOff = try page.item(profile)
        page.page.startEditing(cutOff)
        #expect(page.page.editing?.words == profile && page.page.editing?.canBeUsed == false)
        page.page.editing?.words = whole
        await page.page.useEdited()
        #expect(page.editor.content.summary == whole && page.decisions.isEmpty)
        #expect(page.page.items.map(\.written) == [profile, whole, orders, trucks])
        #expect(page.page.items[0].decision == CorrectionDecision(kind: .completed, text: whole, action: .undo))
        #expect(page.page.counts == CorrectionCounts(corrections: 3, cutOffs: 0))
        await page.page.use(page.page.items[1])
        #expect(page.page.items[0].decision?.action == CorrectionDecision.Action.none, "the later one is undone first")
        #expect(Set(page.page.items.map(\.id)).count == 4)
        await page.page.undo(page.page.items[1])
        await page.page.undo(page.page.items[0])
        #expect(page.editor.content.summary == profile && page.page.items[0].standing == .cutOff)
        #expect(page.page.items.count == 3)
    }

    @Test("a sentence left as it is is never said cut off again, and its correction is asked for then")
    func leaveAsItIs() async throws {
        let page = try await CorrectionsPage()
        page.correcting.answers(profile, .proposal(CorrectingFake.correction(profile + "…")))
        #expect(!page.correcting.asked.contains(profile))
        await page.page.leaveAsItIs(try page.item(profile))
        #expect(page.correcting.asked.last == profile + "!")
        #expect(page.page.items[0].decision?.kind == .leftAsItIs)
        #expect(page.page.counts == CorrectionCounts(corrections: 3, cutOffs: 0))
        await page.page.keep(page.page.items[1])
        page.page.startVisit()
        #expect(page.page.counts.cutOffs == 0 && page.page.alreadyDecided.map(\.written) == [profile])
        #expect(page.page.alreadyDecided[0].decision?.kind == .kept)
    }

    @Test("after the last decision the focus goes to the title, which says that all is decided")
    func allDecided() async throws {
        let page = try await CorrectionsPage()
        await page.page.use(try page.item(trucks))
        #expect(page.page.focus == .item(try page.item(profile).id), "the first one left, from the end")
        await page.page.leaveAsItIs(try page.item(profile))
        await page.page.keep(try page.item(orders))
        #expect(page.page.focus == .title && page.page.status == .allDecided && page.page.counts.toDecide == 0)
        #expect(page.page.items.count == 3 && page.page.alreadyDecided.isEmpty)
    }

    @Test("a second tap on a card changes nothing, and is no problem")
    func twoTaps() async throws {
        let page = try await CorrectionsPage(), item = try page.item(orders)
        await page.page.use(item)
        await page.page.use(item)
        await page.page.keep(item)
        #expect(page.page.problem == nil && page.decisions.count == 1 && page.work.hasPrefix(ordersRight))
    }

    // MARK: The next visits

    @Test("at the next visit a decided card is under Already reviewed, and opened again it changes nothing by itself")
    func review() async throws {
        let page = try await CorrectionsPage()
        await page.page.use(try page.item(orders))
        page.page.startVisit()
        #expect(page.page.items.map(\.written) == [profile, trucks])
        let before = try page.before(orders), shown = page.editor.shownCV
        #expect(before.decision == CorrectionDecision(kind: .used, text: ordersRight, action: .review))
        await page.page.review(before)
        let open = try page.before(orders)
        #expect(open.standing == .proposed(CorrectingFake.correction(ordersRight)) && open.id == before.id)
        #expect(page.editor.shownCV == shown && page.page.counts.toDecide == 2, "it is no card to decide")
        page.page.closeReview(open)
        #expect(try page.before(orders) == before)
        await page.page.review(before)
        await page.page.keep(try page.before(orders))
        #expect(page.work == orders + "\n" + trucks && page.page.items.count == 2)
        #expect(try page.before(orders).decision == CorrectionDecision(kind: .kept, text: orders, action: .undo))
        await page.page.undo(try page.before(orders))
        #expect(page.work == ordersRight + "\n" + trucks && page.decisions.map(\.kind) == [.used])
        #expect(try page.before(orders).decision?.action == .review)
    }

    @Test("a correction the person had changed opens again with both texts, and its field with their words")
    func reviewOfAnEdit() async throws {
        let page = try await CorrectionsPage()
        page.page.startEditing(try page.item(orders))
        page.page.editing?.words = "Preparo ordini."
        await page.page.useEdited()
        page.page.startVisit()
        await page.page.review(try page.before(orders))
        let open = try page.before(orders)
        #expect(open.written == orders && open.standing == .proposed(CorrectingFake.correction(ordersRight)))
        page.page.startEditing(open)
        #expect(page.page.editing?.words == "Preparo ordini.")
    }

    @Test("a sentence left as it is opens again as cut off, and can be completed then")
    func reviewOfACutOff() async throws {
        let page = try await CorrectionsPage()
        await page.page.leaveAsItIs(try page.item(profile))
        page.page.startVisit()
        await page.page.review(try page.before(profile))
        let open = try page.before(profile)
        #expect(open.standing == .cutOff && page.page.counts.cutOffs == 0)
        page.page.startEditing(open)
        page.page.editing?.words = profile + " tutti."
        await page.page.useEdited()
        #expect(page.editor.content.summary == profile + " tutti." && page.decisions.isEmpty)
        #expect(try page.before(profile).decision?.kind == .completed)
    }

    @Test("a decision whose text the person then changed leaves Already reviewed, and the new text is asked for")
    func editedAfterADecision() async throws {
        let page = try await CorrectionsPage()
        await page.page.use(try page.item(orders))
        page.page.startVisit()
        page.editor.content.experiences[0].description = "Preparo gli ordini e le bolle\n" + trucks
        #expect(page.page.alreadyDecided.isEmpty && page.decisions.isEmpty)
        await page.page.load()
        #expect(page.correcting.asked.last == "Preparo gli ordini e le bolle")
    }

    @Test("closing the app halfway keeps what was decided: the rest is proposed again, and the CV is as it was left")
    func relaunch() async throws {
        let first = try await CorrectionsPage()
        await first.page.use(try first.item(orders))
        await first.page.leaveAsItIs(try first.item(profile))
        await first.editor.saveNow()
        let editor = await first.world.editor(on: first.stored)
        let again = CorrectionsViewModel(
            editor: editor, correcting: first.correcting, languages: [], languageDetector: LanguageDetectorStub())
        await again.load()
        #expect(again.items.map(\.written) == [trucks])
        #expect(again.alreadyDecided.map(\.written) == [profile, orders])
        #expect(again.alreadyDecided.map(\.decision?.kind) == [.leftAsItIs, .used])
        #expect(editor.content.experiences[0].description == ordersRight + "\n" + trucks)
    }

    // MARK: Words typed in a field, at the next visit

    @Test("words typed in a field are in it when the page is opened again; Cancel, or using them, ends it")
    func fieldKept() async throws {
        let page = try await CorrectionsPage()
        try page.type("Preparo ordini.", on: orders)
        page.leaveAndOpen()
        #expect(page.page.editing?.words == "Preparo ordini.")
        #expect(page.page.items.map(\.written) == [profile, orders, trucks], "the field is on its card")
        #expect(try page.fieldCard == page.item(orders))
        page.page.stopEditing()
        page.leaveAndOpen()
        #expect(page.page.editing == nil, "Cancel throws them away")
        try page.type("Preparo ordini.", on: orders)
        page.leaveAndOpen()
        await page.page.useEdited()
        #expect(page.work == "Preparo ordini.\n" + trucks && page.page.editing == nil && page.page.problem == nil)
        page.leaveAndOpen()
        #expect(page.page.editing == nil && page.page.status == .toDecide(2))
    }

    @Test("a field left as it was is closed when the page is opened again, on a card to decide or on a decided one")
    func untouchedFieldClosed() async throws {
        let page = try await CorrectionsPage()
        for written in [orders, profile] {
            page.page.startEditing(try page.item(written))
            page.leaveAndOpen()
            #expect(page.page.editing == nil, "\(written)")
        }
        try page.type("Preparo ordini.", on: orders)
        await page.page.useEdited()
        page.leaveAndOpen()
        await page.page.review(try page.before(orders))
        page.page.startEditing(try page.before(orders))
        page.leaveAndOpen()
        #expect(try page.page.editing == nil && page.before(orders).decision?.action == .review)
    }

    @Test("words typed on a decided card opened again are there at the next visit, and Cancel leaves the card open")
    func fieldKeptInAReview() async throws {
        let page = try await CorrectionsPage()
        await page.page.use(try page.item(orders))
        page.leaveAndOpen()
        await page.page.review(try page.before(orders))
        page.page.startEditing(try page.before(orders))
        page.page.editing?.words = "Preparo ordini."
        page.leaveAndOpen()
        #expect(page.page.editing?.words == "Preparo ordini.")
        #expect(try page.fieldCard == page.before(orders) && page.page.status == .toDecide(2))
        page.page.stopEditing()
        #expect(try page.before(orders).standing == .proposed(CorrectingFake.correction(ordersRight)))
        page.leaveAndOpen()
        #expect(try page.before(orders).decision?.kind == .used)
    }

    @Test("words typed stay with their text when a line added above moves it, and go on its line")
    func fieldFollowsItsText() async throws {
        let page = try await CorrectionsPage()
        try page.type("Scaricavo camion.", on: trucks)
        page.editor.content.experiences[0].description = "Facevo i turni\n" + orders + "\n" + trucks
        page.leaveAndOpen()
        #expect(page.page.editing?.words == "Scaricavo camion.")
        #expect(try page.fieldCard == page.item(trucks) && page.page.items.count == 3)
        await page.page.useEdited()
        #expect(page.work == "Facevo i turni\n" + orders + "\nScaricavo camion." && page.page.problem == nil)
    }

    @Test("words typed on the correction of a sentence just completed are on its card at the next visit")
    func fieldOnALaterCard() async throws {
        let page = try await CorrectionsPage(), whole = profile + " gli altri"
        page.correcting.answers(whole, .proposal(CorrectingFake.correction(whole + ".")))
        try page.type(whole, on: profile)
        await page.page.useEdited()
        try page.type(whole + "!", on: whole)
        page.leaveAndOpen()
        #expect(page.page.editing?.words == whole + "!" && page.page.items.map(\.written) == [whole, orders, trucks])
        #expect(try page.fieldCard == page.item(whole))
    }

    @Test("words typed for a text changed since stand on a card of their own, and are never put over the new text",
          arguments: [(orders, "Preparo pacchi"), (profile, "Mi piace parlare con")])
    func fieldOfATextChanged(written: String, now: String) async throws {
        let page = try await CorrectionsPage()
        page.correcting.answers("Preparo pacchi", .proposal(CorrectingFake.correction("Preparo i pacchi.")))
        try page.type("Parole mie.", on: written)
        page.editor.content.summary = page.editor.content.summary.replacingOccurrences(of: written, with: now)
        page.editor.content.experiences[0].description = page.work.replacingOccurrences(of: written, with: now)
        let shown = page.editor.shownCV
        page.leaveAndOpen()
        await page.page.load()
        #expect(page.page.editing?.words == "Parole mie." && page.fieldCard?.written == written)
        #expect(page.page.items.count == 4 && page.page.items.contains { $0.written == now }, "the new one has its own")
        #expect(Set(page.page.items.map(\.id)).count == 4 && page.page.status == .toDecide(4))
        #expect(page.fieldCard?.isTextGone == true && page.page.editing?.canBeUsed == false, "the card says so at once")
        await page.page.useEdited()
        #expect(page.editor.shownCV == shown && page.page.editing?.words == "Parole mie." && page.page.problem == nil)
        page.page.stopEditing()
        #expect(page.page.items.count == 3 && page.page.problem == nil)
    }

    @Test("the end typed for a sentence that goes on in the line written under it since is not put in it",
          arguments: [true, false])
    func fieldOfASentenceThatGoesOn(isLeft: Bool) async throws {
        let page = try await CorrectionsPage(), goesOn = profile + "\ni miei colleghi."
        try page.type(profile + " i colleghi.", on: profile)
        page.editor.content.summary = goesOn
        if isLeft { page.leaveAndOpen() }
        await page.page.useEdited()
        #expect(page.editor.content.summary == goesOn)
        #expect(page.page.editing?.words == profile + " i colleghi." && page.fieldCard?.written == profile)
        #expect(page.page.problem == (isLeft ? nil : .textChanged), "on opening, the card itself says so")
    }

    @Test("words typed go in the CV once their text, changed since, is back")
    func fieldOfATextThatComesBack() async throws {
        let page = try await CorrectionsPage()
        try page.type("Parole mie.", on: orders)
        page.editor.content.experiences[0].description = "Preparo pacchi\n" + trucks
        page.leaveAndOpen()
        page.editor.content.experiences[0].description = orders + "\n" + trucks
        page.leaveAndOpen()
        #expect(try page.fieldCard == page.item(orders) && page.page.items.count == 3)
        #expect(page.fieldCard?.isTextGone == false && page.page.editing?.canBeUsed == true)
        await page.page.useEdited()
        #expect(page.work == "Parole mie.\n" + trucks)
    }

    @Test("a decided card with words typed on it stays under Already reviewed when its text goes and comes back")
    func fieldInAReviewOfATextThatComesBack() async throws {
        let page = try await CorrectionsPage()
        await page.page.use(try page.item(orders))
        page.leaveAndOpen()
        await page.page.review(try page.before(orders))
        page.page.startEditing(try page.before(orders))
        page.page.editing?.words = "Parole mie."
        page.editor.content.experiences[0].description = "Preparo pacchi\n" + trucks
        page.leaveAndOpen()
        #expect(page.fieldCard?.isToDecide == true && page.page.alreadyDecided.isEmpty)
        page.editor.content.experiences[0].description = ordersRight + "\n" + trucks
        page.leaveAndOpen()
        #expect(try page.fieldCard == page.before(orders) && page.page.editing?.item == page.before(orders))
        await page.page.useEdited()
        #expect(page.work == "Parole mie.\n" + trucks)
        #expect(page.page.items.map(\.written) == [profile, trucks])
        #expect(try page.before(orders).decision == CorrectionDecision(kind: .edited, text: "Parole mie.", action: .undo))
    }

    @Test("the field is under the name its job has at the next visit")
    func fieldOfAJobRenamed() async throws {
        let page = try await CorrectionsPage()
        try page.type("Parole mie.", on: orders)
        page.editor.content.experiences[0].company = "Venn Logistica"
        page.leaveAndOpen()
        #expect(page.page.editing?.item.place == .entry(.experiences, .text("Venn Logistica")))
        #expect(try page.page.editing?.item == page.item(orders))
    }

    @Test("words typed for a job taken out of the CV can still be read, under its name, also with no other card")
    func fieldOfAJobGone() async throws {
        let page = try await CorrectionsPage(summary: "")
        try page.type("Parole mie.", on: orders)
        let place = try page.item(orders).place
        page.editor.content.experiences = []
        page.leaveAndOpen()
        #expect(page.page.editing?.words == "Parole mie." && page.page.items.map(\.place) == [place])
        #expect(page.fieldCard != nil && page.page.isInTheMenu && page.page.content == .cards(saysAllDecided: false))
        #expect(page.page.status == .toDecide(1))
        page.page.stopEditing()
        #expect(page.page.items.isEmpty && page.page.status == .nothing)
    }

    @Test("words typed for a text decided elsewhere stand beside the decision, which they do not replace")
    func fieldOfATextDecidedElsewhere() async throws {
        let page = try await CorrectionsPage()
        let other = CorrectionsViewModel(
            editor: page.editor, correcting: page.correcting, languages: [], languageDetector: page.words)
        try page.type("Parole mie.", on: orders)
        await other.keep(try #require(other.items.first { $0.written == orders }))
        page.leaveAndOpen()
        #expect(try page.page.editing?.words == "Parole mie." && page.fieldCard?.id != page.before(orders).id)
        #expect(page.fieldCard?.isTextGone == true)
        await page.page.useEdited()
        #expect(page.decisions.map(\.kind) == [.kept])
        #expect(page.work == orders + "\n" + trucks)
    }

    @Test("words typed stay on the screen in a CV whose language changed, and go in it: the text is the same",
          arguments: ["en", "pl"])
    func fieldInAnotherLanguage(tag: String) async throws {
        let page = try await CorrectionsPage()
        try page.type("Parole mie.", on: orders)
        await page.editor.setDocumentLanguage(tag)
        page.leaveAndOpen()
        #expect(page.page.editing?.words == "Parole mie." && page.fieldCard?.written == orders)
        await page.page.load()
        #expect(page.fieldCard?.written == orders)
        await page.page.useEdited()
        #expect(page.work == "Parole mie.\n" + trucks && page.page.editing == nil && page.page.problem == nil)
    }

    @Test("a tap that opens the field of another card leaves the words typed where they are, and opens it once they go",
          arguments: [true, false])
    func fieldOfAnotherCard(isTextGone: Bool) async throws {
        let page = try await CorrectionsPage()
        try page.type("Parole mie.", on: orders)
        if isTextGone { page.editor.content.experiences[0].description = trucks }
        page.leaveAndOpen()
        let field = page.page.editing
        for written in [trucks, profile] {
            #expect(page.page.startEditing(try page.item(written)) == false, "the screen leads to the open field")
            #expect(page.page.editing?.words == "Parole mie." && page.page.editing == field, "\(written)")
        }
        page.page.stopEditing()
        page.page.startEditing(try page.item(trucks))
        #expect(page.page.editing?.words == trucksRight)
        page.page.startEditing(try page.item(profile))
        #expect(page.page.editing?.words == profile, "a field left as it was gives way")
    }

    @Test("the field on a correction stays on the screen when the completion it was made on is undone")
    func fieldOfACompletionUndone() async throws {
        let page = try await CorrectionsPage(), whole = profile + " gli altri"
        page.correcting.answers(whole, .proposal(CorrectingFake.correction(whole + ".")))
        try page.type(whole, on: profile)
        await page.page.useEdited()
        try page.type("Parole mie.", on: whole)
        await page.page.undo(page.page.items[0])
        #expect(page.editor.content.summary == profile && page.fieldCard?.written == whole)
        #expect(page.fieldCard?.isTextGone == false, "the page was open: a tap says so")
        await page.page.useEdited()
        #expect(page.editor.content.summary == profile && page.page.problem == .textChanged)
    }

    // MARK: What can go wrong

    @Test("a correction of the text before is refused once the person changed it, and an open field keeps its words")
    func staleProposal() async throws {
        let page = try await CorrectionsPage(), old = try page.item(orders)
        page.page.startEditing(old)
        page.editor.content.experiences[0].description = "Preparo pacchi\n" + trucks
        await page.page.use(old)
        #expect(page.page.problem == .textChanged && page.work == "Preparo pacchi\n" + trucks)
        await page.page.useEdited()
        #expect(page.page.editing?.words == ordersRight && page.decisions.isEmpty)
        await page.page.use(try page.item(trucks))
        #expect(page.page.problem == nil && page.work == "Preparo pacchi\n" + trucksRight)
    }

    @Test("a correction made longer than a text can be says that it is too large, and the field keeps the words")
    func tooLong() async throws {
        let page = try await CorrectionsPage()
        let long = String(repeating: "b", count: CVLimits.maxTextCharacters + 1)
        page.page.startEditing(try page.item(orders))
        page.page.editing?.words = long
        await page.page.useEdited()
        #expect(page.page.problem == .noRoom && page.page.editing?.words == long)
        #expect(page.work == orders + "\n" + trucks && page.decisions.isEmpty)
    }

    @Test("a correction that makes two lines equal is shown, turned round and undone on its own line")
    func equalLines() async throws {
        let right = "Lavoro in città.", wrong = "Lavoro in citta."
        let page = try await CorrectionsPage(summary: "", correcting: CorrectingFake([
            wrong: .proposal(CorrectingFake.correction(right))]))
        page.editor.content.experiences[0].description = right + "\n" + wrong
        await page.page.load()
        await page.page.use(try page.item(wrong))
        #expect(page.work == right + "\n" + right && page.page.items.map(\.id.line) == [1])
        page.page.startVisit()
        await page.page.review(try page.before(wrong))
        await page.page.keep(try page.before(wrong))
        #expect(page.work == right + "\n" + wrong)
        await page.page.undo(try page.before(wrong))
        #expect(page.work == right + "\n" + right && page.decisions.map(\.kind) == [.used])
    }

    @Test("a sentence completed into the words of the line above has its card, and its undo, on its own line")
    func completedIntoAnEqualLine() async throws {
        let whole = "Scarico con cura", cut = "Scarico con"
        let page = try await CorrectionsPage(summary: "", correcting: CorrectingFake())
        page.editor.content.experiences[0].description = whole + "\n" + cut
        page.page.startEditing(try page.item(cut))
        page.page.editing?.words = whole
        await page.page.useEdited()
        #expect(page.page.items.map(\.text.line) == [1])
        await page.page.undo(try page.item(cut))
        #expect(page.work == whole + "\n" + cut)
    }

    @Test("a save that fails keeps the decision in the CV shown, and the next one stores it")
    func failedSave() async throws {
        let page = try await CorrectionsPage()
        page.world.editing.writeErrors.withLock { $0 = [EditFailure.unavailable] }
        await page.page.use(try page.item(orders))
        await page.editor.saveNow()
        #expect(page.work.hasPrefix(ordersRight) && page.page.items[1].decision?.kind == .used)
        #expect(try await page.inStore() == page.stored)
        await page.editor.saveNow()
        #expect(try await page.inStore().draft?.decisions.map(\.text) == [ordersRight])
    }

    @Test("two CVs open have their own corrections: a decision on one changes nothing of the other")
    func twoCVs() async throws {
        let world = Editing()
        let first = try await CorrectionsPage(world), second = try await CorrectionsPage(world)
        await first.page.use(try first.item(orders))
        #expect(first.page.counts.corrections == 1 && second.page.counts.corrections == 2)
        #expect(second.work == orders + "\n" + trucks && second.decisions.isEmpty)
        await second.page.keep(try second.item(orders))
        #expect(first.decisions.map(\.kind) == [.used] && second.decisions.map(\.kind) == [.kept])
    }

    @Test("the stored CV taken after a conflict has its own decisions: nothing of this visit is undone on it")
    func conflict() async throws {
        let page = try await CorrectionsPage()
        await page.page.use(try page.item(orders))
        let used = try page.item(orders)
        var other = page.stored
        other.rename("Altrove")
        _ = try await page.world.editing.store.update(other)
        await page.editor.saveNow()
        #expect(page.editor.saveStatus == .conflict)
        await page.editor.reload()
        #expect(page.work == orders + "\n" + trucks)
        #expect(page.page.items.map(\.written) == [profile, orders, trucks] && page.page.status == .toDecide(3))
        await page.page.undo(used)
        #expect(page.page.problem == .textChanged && page.work == orders + "\n" + trucks)
    }

    @Test("the stored CV taken after a conflict with the same decision has it as decided before: nothing to undo")
    func sameDecisionAfterAConflict() async throws {
        let page = try await CorrectionsPage()
        await page.page.use(try page.item(orders))
        let used = try page.item(orders)
        var other = try #require(page.editor.shownCV)
        other.rename("Altrove")
        _ = try await page.world.editing.store.update(other)
        await page.editor.saveNow()
        await page.editor.reload()
        #expect(page.page.items.map(\.written) == [profile, trucks])
        #expect(try page.before(orders).decision?.action == .review)
        await page.page.undo(used)
        #expect(page.page.problem == .textChanged && page.work == ordersRight + "\n" + trucks)
    }

    // MARK: Beside the rest

    @Test("the text of a study is corrected in its own field, which keeps the rest of the row")
    func study() async throws {
        let correcting = CorrectingFake(["stage": .proposal(CorrectingFake.correction("Stage."))])
        let page = try await CorrectionsPage(correcting: correcting)
        #expect(try page.item("stage").place == .entry(.education, .text("Valdarda")))
        await page.page.use(try page.item("stage"))
        #expect(page.editor.content.education[0].description == "Stage.")
        #expect(page.editor.content.education[0].school == "Valdarda" && page.work == orders + "\n" + trucks)
    }

    @Test("the text of a certification is corrected in its own field, under its issuer or else its name")
    func certification() async throws {
        let page = try await CorrectionsPage(
            certifications: [Certification(name: "Patentino", issuer: "", description: "muletto e gru")],
            correcting: CorrectingFake(["muletto e gru": .proposal(CorrectingFake.correction("Muletto e gru"))]))
        #expect(try page.item("muletto e gru").place == .entry(.certifications, .text("Patentino")))
        await page.page.use(try page.item("muletto e gru"))
        #expect(page.editor.content.certifications[0].description == "Muletto e gru")
        #expect(page.editor.content.certifications[0].name == "Patentino")
    }

    @Test("a correction used changes the composed profile while it waits; one used is not corrected piece by piece")
    func composedProfile() async throws {
        let written = "mi piace la squadra"
        let page = try await CorrectionsPage(summary: written, correcting: CorrectingFake([
            written: .proposal(CorrectingFake.correction("Mi piace la squadra."))]))
        let proposing = ProfileProposalViewModel(editor: page.editor, composing: ComposingFake())
        await proposing.load()
        #expect(proposing.proposal?.text.contains("Mi piace la squadra.") == false)
        await page.page.use(try page.item(written))
        let proposal = try #require(proposing.proposal)
        #expect(proposal.text.contains("Mi piace la squadra."))
        await proposing.use(proposal)
        await page.page.load()
        #expect(page.page.items.isEmpty && page.page.alreadyDecided.isEmpty && page.decisions.isEmpty)
        #expect(!page.correcting.asked.contains(proposal.text))
        await proposing.undo()
        #expect(page.decisions.map(\.kind) == [.used])
    }

    @Test("the export's notice is one card: the lines that wait, then the corrections, each only when there are some")
    func exportNotice() async throws {
        let page = try await CorrectionsPage()
        let counts = CorrectionCounts(corrections: 2, cutOffs: 1), none = CorrectionCounts(corrections: 0, cutOffs: 0)
        #expect(page.editor.exportSnapshot()?.corrections == counts)
        #expect(ExportNoticeRow.rows(corrections: counts, linesWaiting: 1) == [.readyLines(1), .corrections(counts)])
        #expect(ExportNoticeRow.rows(corrections: none, linesWaiting: 1) == [.readyLines(1)])
        #expect(ExportNoticeRow.rows(corrections: none, linesWaiting: 0).isEmpty)
        for item in page.page.items where item.standing != .cutOff { await page.page.keep(item) }
        #expect(page.editor.exportSnapshot()?.corrections == CorrectionCounts(corrections: 0, cutOffs: 1))
        let unread = await page.world.editor(on: page.stored)
        #expect(unread.exportSnapshot()?.corrections == none, "nobody asked for them")
    }
}
