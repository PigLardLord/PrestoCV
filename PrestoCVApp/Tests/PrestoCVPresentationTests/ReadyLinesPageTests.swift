import Testing
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Synchronization

/// What the card of the ready lines and their page show, and where the person goes from them (#720).
@MainActor
@Suite("#720 · the card and the page of the ready lines")
struct ReadyLinesPageTests {
    // MARK: The card

    @Test("the card promises phrases to copy and skills to tick, or skills alone where the trade has no phrase")
    func card() async throws {
        let page = try await Page()
        #expect(page.page.card == .skills)
        page.bank.offers { _ in CookLines.offer(examples: CookLines.examples(1, .duties)) }
        await page.page.load()
        #expect(page.page.card == .phrases)
        await page.page.tap(try page.id("k1"))
        #expect(page.page.card == .phrases, "what is ticked changes nothing of it")
    }

    @Test("no card while the lines are read, nor for a trade with none; a question first has the card of the phrases")
    func cardWithNothingToOffer() async throws {
        let page = try await Page()
        #expect(ReadyLinesViewModel.over(page.bank, beside: page.editor).card == nil)
        page.bank.offers { _ in .none }
        await page.page.load()
        #expect(page.page.card == nil && !page.page.isInTheMenu && page.page.showsNothing)
        page.bank.offers { _ in .asks(qualification: "haccp", trade: "Cuoca") }
        await page.page.load()
        #expect(page.page.card == .phrases)
        #expect(page.page.qualificationQuestion == "coach.flag.haccp" && !page.page.showsNothing)
        page.bank.offers { _ in CookLines.offer([LineProposal]()) }
        await page.page.load()
        #expect(page.page.card == nil && page.page.showsNothing)
        page.bank.offers { _ in CookLines.offer([LineProposal](), examples: CookLines.examples(1, .profile)) }
        await page.page.load()
        #expect(page.page.card == .phrases && !page.page.showsNothing)
    }

    @Test("the closed card stays away, and the menu leads to the page from then on, while there is something to offer")
    func closedCard() async throws {
        let page = try await Page()
        #expect(!page.page.isInTheMenu)
        page.page.closeCard()
        #expect(page.page.card == nil && page.page.isInTheMenu)
        await page.page.load()
        #expect(page.page.card == nil && page.page.isInTheMenu)
        page.bank.offers { _ in .none }
        await page.page.load()
        #expect(!page.page.isInTheMenu)
    }

    @Test("the bar says where the save stands until all is stored, then how many skills are in the CV and what waits")
    func barLine() async throws {
        let page = try await Page(waiting: [CookLines.years], ticked: [CookLines.sentence])
        #expect(page.page.barLine == .progress(.waiting(1)), "a phrase ticked before is not counted")
        await page.page.tick(try page.id("k1"))
        #expect(page.page.barLine == .saving(page.editor.saveStatus))
        await page.editor.saveNow()
        #expect(page.page.barLine == .progress(.both(inTheCV: 1, waiting: 1)))
        await page.page.tap(try page.id("p1"))
        await page.editor.saveNow()
        #expect(page.page.barLine == .progress(.inTheCV(1)))
    }

    // MARK: What is to complete

    /// The ids of the lines to complete, in order.
    private func toComplete(of page: Page) -> [String] { page.page.toComplete.map(\.id.line.value) }

    @Test("the lines that wait are to complete, whatever their place, and go from there once in the CV or let go")
    func linesToComplete() async throws {
        #expect(try await Page().page.toComplete.isEmpty)
        let page = try await Page(waiting: [CookLines.years, CookLines.gappedSkill]) { [CookLines.gappedDuty(job: $0)] }
        #expect(toComplete(of: page) == ["p1", "k9", "d2"])
        #expect(page.page.skills?.total == 3, "a skill that waits is not with the others")
        page.page.type("4", in: "years", of: try page.id("p1"))
        await page.page.putIn(try page.id("p1"))
        #expect(toComplete(of: page) == ["k9", "d2"] && page.editor.content.summary == "Cucina da 4 anni.")
        await page.page.tap(try page.id("d2"))
        #expect(toComplete(of: page) == ["k9"])
        page.page.type("3 kg", in: "kilos", of: try page.id("k9"))
        await page.page.putIn(try page.id("k9"))
        #expect(toComplete(of: page).isEmpty && page.skills == ["HACCP", "Impasti fino a 3 kg"])
        #expect(page.page.skills?.inTheCV == 1)
    }

    @Test("a duty that waits goes in the job it was chosen for")
    func waitingDutyKeepsItsJob() async throws {
        let page = try await Page { [CookLines.gappedDuty(job: $0)] }
        let duty = try page.id("d2")
        page.page.type("cento persone", in: "meals", of: duty)
        await page.page.putIn(duty)
        #expect(page.editor.content.experiences.map(\.description) == ["", "Primi piatti.\nPasti per cento persone."])
    }

    // MARK: The skills

    @Test("four skills show first and the rest is counted, until all are asked for")
    func aFewFirst() async throws {
        let page = try await Page()
        page.bank.offers { _ in CookLines.offer(CookLines.many(18)) }
        await page.page.load()
        #expect(shown(of: page) == ["k1", "k2", "k3", "k4"])
        #expect(page.page.skills?.more == 14 && page.page.skills?.total == 18)
        await page.page.tick(try page.id("k18"))
        #expect(page.page.skills?.inTheCV == 1, "a ticked skill counts while it is not shown")
        page.page.showAllSkills()
        #expect(shown(of: page).count == 18 && page.page.skills?.more == 0)
    }

    @Test("one skill left over shows at once", arguments: [(4, 0), (5, 0), (6, 2)])
    func oneLeftOver(count: Int, more: Int) async throws {
        let page = try await Page()
        page.bank.offers { _ in CookLines.offer(CookLines.many(count)) }
        await page.page.load()
        #expect(page.page.skills?.more == more && shown(of: page).count == count - more)
    }

    @Test("the skills of the public databases come after the curated ones, under a heading only where both are")
    func openLines() async throws {
        let page = try await Page()
        page.bank.offers { _ in
            CookLines.offer(CookLines.many(2, "o").map { ($0, CookLines.onet) }
                + CookLines.many(1, "s").map { ($0, CookLines.source) }
                + CookLines.many(1, "k").map { ($0, CookLines.esco) })
        }
        await page.page.load()
        let skills = try #require(page.page.skills)
        #expect(skills.curated.map(\.id) == [try page.id("s1")])
        #expect(skills.open.map(\.id) == [try page.id("o1"), try page.id("o2"), try page.id("k1")])
        #expect(skills.headsTheOpenLines)
        #expect(page.page.hasCuratedLines && page.page.hasMachineTranslations)
        #expect(page.page.credits == [.esco, .onet])
    }

    @Test("a ticked skill that is offered no more stays in sight, before the many of the public databases")
    func withdrawnLineStaysInSight() async throws {
        let page = try await Page()
        await page.page.tick(try page.id("k1"))
        page.bank.offers { _ in CookLines.offer(CookLines.many(6, "o"), from: CookLines.esco) }
        await page.page.load()
        let skills = try #require(page.page.skills)
        #expect(page.page.rows.last?.id == (try page.id("k1")), "the CV lists it last")
        #expect(skills.curated.map(\.id) == [try page.id("k1")])
        #expect(skills.open.count == 3 && skills.more == 3)
    }

    @Test("a trade with skills of the public databases only says so")
    func openLinesOnly() async throws {
        let page = try await Page()
        page.bank.offers { _ in CookLines.offer(CookLines.many(8), from: CookLines.esco) }
        await page.page.load()
        #expect(page.page.skills?.open.count == 4 && page.page.skills?.headsTheOpenLines == false)
        #expect(!page.page.hasCuratedLines && !page.page.hasMachineTranslations)
    }

    @Test("curated skills alone credit no database")
    func noCredits() async throws {
        #expect(try await Page().page.credits.isEmpty)
    }

    // MARK: The answer on a qualification

    /// A page of a person who told the coach `holds` on the food course, which `reserved` ask for, among `lines`, or
    /// the cook's.
    private func page(told holds: Bool, reserving reserved: [String] = ["p1", "k1"],
                      among lines: [LineProposal] = CookLines.skills, waiting: [LineProposal] = [],
                      from source: ReadyLineSource = CookLines.source) async throws -> Page {
        let page = try await Page(waiting: waiting)
        let ids = Set(reserved.compactMap(LineID.init))
        page.bank.offers { told in
            let holds = told["haccp"] ?? holds
            let answered = [
                QualificationAnswer(qualification: "haccp", holds: holds, isRequired: true, name: "Attestato HACCP")]
            return holds ? CookLines.offer(lines, answered: answered, from: source)
                : CookLines.offer(
                    lines.filter { !ids.contains($0.line.id) }, answered: answered, reserved: ids, from: source)
        }
        await page.page.load()
        return page
    }

    @Test("the answer given in the coach is on the page, and its question opens again alone; Back changes nothing")
    func answerGiven() async throws {
        let page = try await page(told: false)
        let answer = try #require(page.page.answers.first)
        #expect(page.page.answers == [
            ReadyLinesAnswer(id: "haccp", holds: false, isRequired: true, toCheck: [], skillToCheck: nil),
        ])
        #expect(answer.question == "coach.flag.haccp")
        page.page.open()
        page.page.reopen(answer)
        #expect(page.page.reopened == answer && page.editor.pages == [.readyLines, .qualification])
        page.editor.pagesChanged(to: [.readyLines])
        #expect(page.page.reopened == nil && page.editor.pages == [.readyLines])
        #expect(page.page.answers == [answer] && page.bank.kept.isEmpty)
        page.page.reopen(answer)
        page.editor.pagesChanged(to: [])
        page.page.open()
        #expect(page.editor.pages == [.readyLines], "the page opens on its lines")
    }

    @Test("the same answer again closes the question, and reads and keeps nothing; the undo before it stays")
    func sameAnswer() async throws {
        let page = try await page(told: false)
        await page.page.tick(try page.id("k2"))
        page.page.open()
        page.page.reopen(try #require(page.page.answers.first))
        let reads = page.bank.asked.count
        await page.page.answer("haccp", holds: false)
        #expect(page.editor.pages == [.readyLines] && page.bank.asked.count == reads && page.bank.kept.isEmpty)
        #expect(page.page.undoable == .ticked)
    }

    @Test("from yes to no the ticked lines stay and are counted to check, until none is left or the answer is yes")
    func linesToCheck() async throws {
        let page = try await page(told: true)
        await page.page.tick(try page.id("k1"))
        await page.page.tick(try page.id("k2"))
        await page.page.answer("haccp", holds: false)
        #expect(page.page.answers == [
            ReadyLinesAnswer(
                id: "haccp", holds: false, isRequired: true, toCheck: ["Gestione delle scorte"], skillToCheck: nil),
        ])
        #expect(page.skills.contains("Gestione delle scorte"))
        #expect(page.page.undoable == nil, "a new answer takes the place of the undo before it")
        await page.page.answer("haccp", holds: true)
        #expect(page.page.answers == [
            ReadyLinesAnswer(id: "haccp", holds: true, isRequired: true, toCheck: [], skillToCheck: nil),
        ])
        await page.page.answer("haccp", holds: false)
        await page.page.untick(try page.id("k1"))
        #expect(page.page.answers.map(\.toCheck.count) == [0])
    }

    /// A page whose CV has the phrase of the profile and the duty ticked with version 1.2, both of which ask for the
    /// food course the person lacks.
    private func pageWithPhrasesToCheck(_ reserved: [String]) async throws -> Page {
        let page = try await Page(ticked: [CookLines.sentence]) { [CookLines.duty(job: $0)] }
        await page.page.tick(try page.id("d1"))
        page.bank.offers { _ in
            CookLines.offer(answered: [
                QualificationAnswer(qualification: "haccp", holds: false, isRequired: true, name: nil)],
                            reserved: Set(reserved.compactMap(LineID.init)))
        }
        await page.page.load()
        return page
    }

    @Test("a phrase ticked before that asks for what the person lacks is quoted in the warning, as the CV has it",
          arguments: [
              (["p3"], ["Cucina di casa."]), (["d1"], ["Preparazione dei pasti."]),
              (["p3", "d1"], ["Cucina di casa.", "Preparazione dei pasti."]), ([], []),
          ])
    func phrasesToCheck(reserved: [String], quoted: [String]) async throws {
        #expect(try await pageWithPhrasesToCheck(reserved).page.answers.map(\.toCheck) == [quoted])
    }

    @Test("a phrase the person has since changed is their own text, and is not in the warning")
    func changedPhraseToCheck() async throws {
        let page = try await pageWithPhrasesToCheck(["p3", "d1"])
        page.editor.content.summary = "Cucina di casa, da sempre."
        #expect(page.page.answers.map(\.toCheck) == [["Preparazione dei pasti."]])
        page.editor.content.summary = "Cucina di casa."
        #expect(page.page.answers.map(\.toCheck) == [["Cucina di casa.", "Preparazione dei pasti."]])
    }

    @Test("after a no the skill that names the qualification is told as the CV has it, until it changes or goes")
    func skillToCheck() async throws {
        let page = try await page(told: true)
        page.editor.content.skills[0].name = " attestato haccp "
        #expect(page.page.answers.map(\.skillToCheck) == [nil], "The person holds it")

        await page.page.answer("haccp", holds: false)
        #expect(page.page.answers.map(\.skillToCheck) == ["attestato haccp"])
        #expect(page.page.answers.map(\.toCheck.count) == [0], "It stands alone, with no phrase to check")
        #expect(page.editor.content.skills.count == 1, "The app removes nothing by itself")

        page.editor.content.skills[0].name = "Attestato HACCP scaduto"
        #expect(page.page.answers.map(\.skillToCheck) == [nil])
        page.editor.content.skills[0].name = "Attestato HACCP"
        #expect(page.page.answers.map(\.skillToCheck) == ["Attestato HACCP"])
        page.editor.content.skills.removeLast()
        #expect(page.page.answers.map(\.skillToCheck) == [nil])
    }

    /// The skills `page` shows, by their ids, in order.
    private func shown(of page: Page) -> [String] {
        (page.page.skills.map { $0.curated + $0.open } ?? []).map(\.id.line.value)
    }

    @Test("a skill the warning counts comes first, ticked, and the count of the rest holds")
    func lineToCheckComesFirst() async throws {
        let page = try await page(told: true, reserving: ["k8"], among: CookLines.many(9))
        await page.page.tick(try page.id("k8"))
        #expect(shown(of: page) == ["k1", "k2", "k3", "k4"], "a tick moves nothing")
        await page.page.answer("haccp", holds: false)
        #expect(page.page.answers.map(\.toCheck.count) == [1])
        #expect(shown(of: page) == ["k8", "k1", "k2", "k3"])
        #expect(page.page.skills?.curated.first?.standing == .inTheCV)
        #expect(page.page.skills?.more == 5 && page.page.skills?.total == 9)
    }

    @Test("the skills the warning counts all show, also when they are more than the page shows at first")
    func manyLinesToCheck() async throws {
        let reserved = ["k2", "k4", "k5", "k6", "k7"]
        let page = try await page(told: true, reserving: reserved, among: CookLines.many(8))
        for line in reserved.reversed() { await page.page.tick(try page.id(line)) }
        await page.page.answer("haccp", holds: false)
        #expect(page.page.answers.map(\.toCheck.count) == [5])
        #expect(shown(of: page) == reserved && page.page.skills?.more == 3)
        await page.page.untick(try page.id("k4"))
        #expect(shown(of: page) == ["k2", "k5", "k6", "k7"] && page.page.skills?.more == 3)
        await page.page.undo()
        #expect(shown(of: page) == reserved, "it comes back where it was")
        page.page.showAllSkills()
        #expect(shown(of: page) == reserved + ["k1", "k3", "k8"] && page.page.skills?.more == 0)
    }

    @Test("undoing a no, and a yes after a no, put the skills back in their order")
    func orderAfterTheNo() async throws {
        let page = try await page(told: true, reserving: ["p2", "k5"], among: CookLines.many(7),
                                  waiting: [CookLines.twoGaps])
        await page.page.tick(try page.id("k5"))
        await page.page.answer("haccp", holds: false)
        #expect(shown(of: page) == ["k5", "k1", "k2", "k3"] && page.page.undoable == .letGo(1))
        await page.page.undo()
        #expect(shown(of: page) == ["k1", "k2", "k3", "k4"] && page.page.skills?.more == 3)
        #expect(page.page.firstWaiting == (try page.id("p2")))
        await page.page.answer("haccp", holds: false)
        #expect(shown(of: page) == ["k5", "k1", "k2", "k3"])
        await page.page.answer("haccp", holds: true)
        #expect(shown(of: page) == ["k1", "k2", "k3", "k4"])
    }

    @Test("taking a skill to check out of the CV hides none of those of the public databases under it")
    func uncheckedLineOverOpenOnes() async throws {
        let page = try await page(told: true, reserving: ["k7"], among: CookLines.many(7), from: CookLines.esco)
        await page.page.tick(try page.id("k7"))
        await page.page.answer("haccp", holds: false)
        #expect(shown(of: page) == ["k7", "k1", "k2", "k3"])
        await page.page.untick(try page.id("k7"))
        #expect(shown(of: page) == ["k1", "k2", "k3", "k4"])
    }

    @Test("undoing a no brings back the waiting lines and the answer given in the coach, and keeps that one")
    func undoOfTheCoachsYes() async throws {
        let page = try await page(told: true, waiting: [CookLines.years])
        await page.page.answer("haccp", holds: false)
        #expect(page.page.undoable == .letGo(1) && page.page.firstWaiting == nil)
        await page.page.undo()
        #expect(page.page.answers.map(\.holds) == [true])
        #expect(try page.row("p1").standing == .waitsForValue)
        #expect(page.bank.kept == [["haccp": false], ["haccp": true]])
    }

    @Test("a yes after a no leaves nothing to undo, so that no older answer comes back")
    func newAnswerReplacesTheUndo() async throws {
        let page = try await page(told: true, waiting: [CookLines.years])
        await page.page.answer("haccp", holds: false)
        await page.page.answer("haccp", holds: true)
        #expect(page.page.undoable == nil)
        await page.page.undo()
        #expect(page.page.answers.map(\.holds) == [true])
    }

    @Test("a no is kept beside the CV before the lines that wait leave the CV")
    func noKeptFirst() async throws {
        let page = try await page(told: true, waiting: [CookLines.years])
        let store = page.world.editing.store, id = page.stored.id, waiting = Mutex<[Int?]>([])
        page.bank.whenKeeping.withLock {
            $0 = {
                let count: Int?
                do { count = try await store.load(id).draft?.proposals.count } catch { count = nil }
                waiting.withLock { $0.append(count) }
            }
        }
        await page.page.answer("haccp", holds: false)
        #expect(waiting.withLock { $0 } == [1] && page.bank.kept == [["haccp": false]])
        #expect(page.page.undoable == .letGo(1))
    }

    @Test("a no is kept beside the CV also while the CV cannot be stored")
    func noKeptInAConflict() async throws {
        let page = try await page(told: true)
        var other = try await page.inStore()
        other.rename("Altrove")
        _ = try await page.world.editing.store.update(other)
        await page.page.tick(try page.id("k2"))
        await page.page.answer("haccp", holds: false)
        await page.editor.saveNow()
        #expect(page.editor.saveStatus == .conflict && page.bank.kept == [["haccp": false]])
    }

    @Test("a no that cannot be kept changes nothing and shows as not saved, until the person goes on or answers again")
    func noNotKept() async throws {
        let page = try await page(told: true, waiting: [CookLines.years])
        let line = try page.id("p1")
        await page.page.tick(try page.id("k3"))
        let undoable = page.page.undoable
        page.bank.failsToKeep.withLock { $0 = true }
        await page.page.answer("haccp", holds: false)
        await page.editor.saveNow()
        #expect(page.page.answers.map(\.holds) == [true] && page.bank.kept.isEmpty)
        #expect(page.page.firstWaiting == line && page.page.undoable == undoable)
        #expect(page.page.barLine == .saving(.failed))
        page.bank.failsToKeep.withLock { $0 = false }
        await page.page.tick(try page.id("k2"))
        await page.editor.saveNow()
        #expect(page.bank.kept.isEmpty && page.page.barLine != .saving(.failed))
        await page.page.answer("haccp", holds: false)
        #expect(page.bank.kept == [["haccp": false]] && page.page.answers.map(\.holds) == [false])
        #expect(page.page.undoable == .letGo(1) && page.page.firstWaiting == nil)
    }

    @Test("a yes that cannot be kept shows as not saved, and the next thing the person does keeps it")
    func yesNotKept() async throws {
        let page = try await page(told: false)
        page.bank.failsToKeep.withLock { $0 = true }
        await page.page.answer("haccp", holds: true)
        await page.editor.saveNow()
        #expect(page.page.answers.map(\.holds) == [true] && page.bank.kept.isEmpty)
        #expect(page.page.barLine == .saving(.failed))
        page.bank.failsToKeep.withLock { $0 = false }
        await page.page.tick(try page.id("k2"))
        await page.editor.saveNow()
        #expect(page.bank.kept == [["haccp": true]])
        #expect(page.page.barLine == .progress(.inTheCV(1)))
    }

    @Test("a read that ends while a no is being kept does not use it up: the lines that wait still go")
    func readInFlightBeforeANo() async throws {
        let page = try await page(told: true, waiting: [CookLines.years])
        let reader = page.page, gate = page.bank.gate
        await gate.close()
        let before = Task { await reader.load() }
        await waitUntil("the read before the no") { await gate.waiting == 1 }
        page.bank.whenKeeping.withLock {
            $0 = {
                await gate.open()
                await before.value
            }
        }
        await page.page.answer("haccp", holds: false)
        #expect(page.page.undoable == .letGo(1) && page.page.firstWaiting == nil)
        #expect(page.page.answers.map(\.holds) == [false])
    }

    @Test("a yes that waits for the CV to be stored is not kept once the person said no meanwhile")
    func noWhileTheCVIsStored() async throws {
        let page = try await page(told: false)
        await page.world.editing.gate.close()
        await page.page.tick(try page.id("k2"))
        let yes = await begun { await page.page.answer("haccp", holds: true) }
        await waitUntil("the CV's write") { await page.world.editing.gate.waiting == 1 }
        let no = await begun { await page.page.answer("haccp", holds: false) }
        await page.world.editing.gate.open()
        await yes.value
        await no.value
        #expect(page.bank.kept == [["haccp": false]])
        #expect(page.page.answers.map(\.holds) == [false])
    }

    @Test("a yes given while a no is being kept is the answer, whether that no could be kept or not",
          arguments: [true, false])
    func yesWhileKeepingANo(noIsKept: Bool) async throws {
        let page = try await page(told: true, waiting: [CookLines.years])
        let reader = page.page, bank = page.bank, yes = Mutex<Task<Void, Never>?>(nil)
        bank.failsToKeep.withLock { $0 = !noIsKept }
        bank.whenKeeping.withLock {
            $0 = {
                guard yes.withLock({ $0 == nil }) else { return bank.failsToKeep.withLock { $0 = false } }
                let task = await begun { await reader.answer("haccp", holds: true) }
                yes.withLock { $0 = task }
            }
        }
        await page.page.answer("haccp", holds: false)
        await yes.withLock { $0 }?.value
        await page.editor.saveNow()
        #expect(bank.kept == (noIsKept ? [["haccp": false], ["haccp": true]] : [["haccp": true]]))
        #expect(page.page.answers.map(\.holds) == [true])
        #expect(try page.row("p1").standing == .waitsForValue)
        #expect(page.page.barLine != .saving(.failed))
    }

    @Test("an answer already kept is never kept again: one given later in another window stays")
    func answerOfAnotherWindow() async throws {
        let page = try await page(told: false)
        await page.page.answer("haccp", holds: true)
        page.bank.answersElsewhere("haccp", holds: false)
        await page.page.load()
        #expect(page.page.answers.map(\.holds) == [false] && page.bank.kept == [["haccp": true]])
    }

    @Test("an answer changed while the one before it is being kept is kept after it")
    func answerWhileKeeping() async throws {
        let page = try await page(told: false)
        let reader = page.page, asked = Mutex(false)
        let second = Mutex<Task<Void, Never>?>(nil)
        page.bank.whenKeeping.withLock {
            $0 = {
                guard asked.withLock({ let first = !$0; $0 = true; return first }) else { return }
                let task = await begun { await reader.answer("haccp", holds: false) }
                second.withLock { $0 = task }
            }
        }
        await page.page.answer("haccp", holds: true)
        await second.withLock { $0 }?.value
        #expect(page.bank.kept == [["haccp": true], ["haccp": false]])
        #expect(page.page.answers.map(\.holds) == [false])
    }

    @Test("a yes is kept beside the CV only once the CV is stored")
    func keptOnceStored() async throws {
        let page = try await page(told: false)
        var other = try await page.inStore()
        other.rename("Altrove")
        _ = try await page.world.editing.store.update(other)
        await page.page.tick(try page.id("k2"))
        await page.page.answer("haccp", holds: true)
        #expect(page.editor.saveStatus == .conflict && page.bank.kept.isEmpty)
        #expect(page.page.answers.map(\.holds) == [true])
        await page.editor.reload()
        await page.page.load()
        #expect(page.bank.kept == [["haccp": true]])
    }

    @Test("a no with no close trade leaves no card, and the menu leads to the answer, also once the CV is opened again")
    func noWithoutACloseTrade() async throws {
        let page = try await page(told: true, reserving: ["k1", "k2", "k3"])
        await page.page.answer("haccp", holds: false)
        #expect(page.page.hasNoLines && !page.page.showsNothing && page.page.answers.count == 1)
        #expect(page.page.card == nil && page.page.isInTheMenu)
        let again = ReadyLinesViewModel.over(page.bank, beside: await page.world.editor(on: page.stored))
        #expect(!again.isInTheMenu, "The answers are not read yet")
        await again.load()
        #expect(again.card == nil && again.isInTheMenu && again.answers.map(\.holds) == [false])
        await again.answer("haccp", holds: true)
        #expect(again.card != nil && !again.isInTheMenu)
    }

    @Test("a CV put in another language has no card, and its page is in the menu with the lines it has and the warning")
    func anotherLanguage() async throws {
        let page = try await Page(waiting: [CookLines.years])
        let needy = Set([try page.id("k1").line])
        page.bank.offers { _ in
            CookLines.offer(CookLines.skills.filter { !needy.contains($0.line.id) }, answered: [
                QualificationAnswer(qualification: "haccp", holds: false, isRequired: true, name: nil)], reserved: needy)
        }
        await page.page.tick(try page.id("k1"))
        await page.page.load()
        #expect(page.page.card != nil && !page.page.isInTheMenu)
        let before = page.page.occasion

        await page.editor.setDocumentLanguage("en")
        #expect(page.page.occasion != before, "The view reads the lines again")
        page.bank.offers { _ in
            CookLines.offer([] as [LineProposal], answered: [
                QualificationAnswer(qualification: "haccp", holds: false, isRequired: true, name: nil)], reserved: needy,
                inAnotherLanguage: true)
        }
        await page.page.load()

        #expect(page.bank.asked.last?.language == "en")
        #expect(page.page.card == nil && page.page.isInTheMenu)
        #expect(page.standings == [.waitsForValue, .inTheCV])
        #expect(page.page.answers.map(\.toCheck.count) == [1])
        await page.page.fill("years", of: try page.id("p1"), with: "4")
        await page.page.tick(try page.id("p1"))
        #expect(page.standings == [.inTheCV] && page.page.count.waiting == 0)
    }

    // MARK: A line with a gap

    @Test("a line with a gap goes in the CV once its value is written, as one change that undo takes back")
    func fillTheGap() async throws {
        let page = try await Page(waiting: [CookLines.years])
        let line = try page.id("p1")
        #expect(try page.row("p1").fields
            == [ReadyLineField(token: "years")] && page.row("p1").standing == .waitsForValue)
        #expect(!page.page.canPutIn(line))
        await page.page.putIn(line)
        #expect(try page.row("p1").standing == .waitsForValue, "without a value nothing goes in")
        for value in ["  ", "molti", "0", "1000", "4 5"] {
            page.page.type(value, in: "years", of: line)
            #expect(!page.page.canPutIn(line), "\(value) is no number of years")
            await page.page.putIn(line)
            #expect(try page.row("p1").standing == .waitsForValue && page.editor.content.summary.isEmpty,
                    "\(value) goes nowhere")
        }
        page.page.type(" 4", in: "years", of: line)
        #expect(page.page.canPutIn(line))
        await page.page.putIn(line)
        #expect(page.editor.content.summary == "Cucina da 4 anni." && page.page.undoable == .ticked)
        #expect(!page.page.canPutIn(line))
        await page.page.undo()
        #expect(page.editor.content.summary.isEmpty)
        #expect(try page.row("p1").standing == .waitsForValue && page.page.typed("years", of: line) == " 4")
    }

    @Test("a line with two gaps waits for both, each asked with its own question")
    func twoGaps() async throws {
        let page = try await Page(waiting: [CookLines.twoGaps])
        let line = try page.id("p2")
        #expect(try page.row("p2").fields.map(\.question) == ["coach.question.years", "coach.question.employer"])
        #expect(try page.row("p2").fields.map(\.isNumber) == [true, false])
        page.page.type("1", in: "years", of: line)
        #expect(!page.page.canPutIn(line))
        page.page.type("Osteria", in: "employer", of: line)
        await page.page.putIn(line)
        #expect(page.editor.content.summary == "Da 1 anno presso Osteria.")
    }

    @Test("what is written for a line stays with it: another line that asks the same shows its own")
    func typedByLine() async throws {
        let page = try await Page(waiting: [CookLines.years, CookLines.twoGaps])
        let first = try page.id("p1"), second = try page.id("p2")
        page.page.type("4", in: "years", of: first)
        #expect(page.page.typed("years", of: second).isEmpty)
        page.page.type("7", in: "years", of: second)
        #expect(page.page.typed("years", of: first) == "4")
    }

    @Test("after an undo VoiceOver goes to the line that changed where it is on the screen, else to the title")
    func spotAfterUndo() async throws {
        let page = try await Page(waiting: [CookLines.years])
        page.bank.offers { _ in CookLines.offer(CookLines.many(8)) }
        await page.page.load()
        let shown = try page.id("k1"), behind = try page.id("k8"), waiting = try page.id("p1")
        await page.page.tick(shown)
        let undone = await page.page.undo()
        #expect(undone == [shown])
        #expect(page.page.spot(afterUndoing: undone, onScreen: [shown]) == .line(shown))
        #expect(page.page.spot(afterUndoing: undone, onScreen: [behind]) == .title, "it is scrolled away")
        #expect(page.page.spot(afterUndoing: [behind], onScreen: [behind]) == .title, "the page does not list it")
        #expect(page.page.spot(afterUndoing: [behind, shown], onScreen: [behind, shown]) == .line(shown))
        #expect(page.page.spot(afterUndoing: [waiting], onScreen: [waiting]) == .line(waiting), "it waits at the top")
        let nothing = await page.page.undo()
        #expect(nothing.isEmpty)
    }

    @Test("once a line to complete is done VoiceOver goes to the next one that waits, and after the last to the title")
    func spotAfterCompleting() async throws {
        let page = try await Page(waiting: [CookLines.years, CookLines.twoGaps])
        let first = try page.id("p1"), second = try page.id("p2")
        #expect(page.page.spot(afterCompleting: first) == .line(second))
        #expect(page.page.spot(afterCompleting: second) == .line(first))
        await page.page.tap(first)
        #expect(page.page.spot(afterCompleting: second) == .title)
    }

    @Test("the gap of a number keeps the noun that follows the number, so that the line reads as it will in the CV")
    func nounOfANumber() async throws {
        let page = try await Page(waiting: [CookLines.years])
        #expect(try page.row("p1").pieces == [.text("Cucina da "), .gap(token: "years", noun: "anni"), .text(".")])
    }

    @Test("a gap that is a trade's own has no question of its own")
    func ownQuestion() {
        #expect(ReadyLineField(token: "meals").question == nil)
    }

    @Test("a tap on a line in the CV takes it out")
    func tapTwice() async throws {
        let page = try await Page()
        await page.page.tap(try page.id("k1"))
        #expect(page.skills == ["HACCP", "Gestione delle scorte"])
        await page.page.tap(try page.id("k1"))
        #expect(page.skills == ["HACCP"])
    }

    // MARK: The page over the form

    @Test("the page takes the place of any other, and Back closes it")
    func pages() async throws {
        let page = try await Page()
        page.editor.openDetails()
        page.page.open()
        #expect(page.editor.pages == [.readyLines] && page.editor.showsAPage)
        page.editor.pagesChanged(to: [])
        #expect(page.editor.pages.isEmpty)
    }

    @Test("the export's notice closes the sheet and leads to the first line that waits, at the top of the page")
    func review() async throws {
        let bank = OfferingFake(), world = Editing(), shell = world.shell(bank: bank)
        #expect(shell.readyLines == nil)
        var cv = CV(id: world.editing.ids.next(), title: "Cucina", personal: PersonalDetails(fullName: "Mara Ellison"))
        try cv.keep(CookLines.twoGaps)
        try cv.keep(CookLines.gappedSkill)
        _ = shell.open(.stored(CVReference(id: try await world.editing.store.create(cv).id)))
        let editor = try #require(shell.editor), lines = try #require(shell.readyLines)
        await editor.load()
        await lines.load()
        shell.openExport()
        #expect(shell.exportSheet != nil && editor.exportSnapshot()?.linesWaiting == 2)
        shell.review(.readyLines(2))
        #expect(shell.exportSheet == nil && editor.pages == [.readyLines])
        #expect(lines.lineToShow == ReadyLineID(line: try #require(LineID("p2"))))
        lines.lineWasShown()
        #expect(lines.lineToShow == nil)
    }
}

/// Starts `work`, and gives it back once it has run up to its first wait.
@MainActor
private func begun(_ work: @escaping @MainActor () async -> Void) async -> Task<Void, Never> {
    let started = AsyncStream<Void>.makeStream()
    let task = Task { @MainActor in
        started.continuation.finish()
        await work()
    }
    for await _ in started.stream {}
    return task
}
