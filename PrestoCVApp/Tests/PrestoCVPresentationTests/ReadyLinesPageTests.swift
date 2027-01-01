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

    @Test("the card counts the lines, and says how many are in the CV and how many wait once one is ticked")
    func card() async throws {
        let page = try await Page()
        #expect(page.page.card == ReadyLinesCard(offered: 3, progress: .noneTicked))
        await page.page.tap(try page.id("p1"))
        #expect(page.page.card == ReadyLinesCard(offered: 3, progress: .waiting(1)))
        await page.page.tap(try page.id("k1"))
        #expect(page.page.card == ReadyLinesCard(offered: 3, progress: .both(inTheCV: 1, waiting: 1)))
        await page.page.tap(try page.id("p1"))
        #expect(page.page.card == ReadyLinesCard(offered: 3, progress: .inTheCV(1)))
    }

    @Test("no card while the lines are read, nor for a trade with none; a question or a missing job gives no number")
    func cardWithoutANumber() async throws {
        let page = try await Page(jobs: [])
        #expect(ReadyLinesViewModel(editor: page.editor, offering: page.bank).card == nil)
        page.bank.offers { _, _ in .none }
        await page.page.load()
        #expect(page.page.card == nil && !page.page.isInTheMenu && page.page.showsNothing)
        page.bank.offers { _, _ in .asks(qualification: "haccp", trade: "Cuoca") }
        await page.page.load()
        #expect(page.page.card == ReadyLinesCard(offered: nil, progress: .noneTicked))
        #expect(page.page.qualificationQuestion == "coach.flag.haccp" && !page.page.showsNothing)
        page.bank.offers { _, _ in CookLines.offer([LineProposal](), withoutAJob: 4) }
        await page.page.load()
        #expect(page.page.card == ReadyLinesCard(offered: nil, progress: .noneTicked))
        page.bank.offers { _, _ in CookLines.offer([LineProposal]()) }
        await page.page.load()
        #expect(page.page.card == nil)
    }

    @Test("the closed card stays away, and the menu leads to the page from then on, while there is something to offer")
    func closedCard() async throws {
        let page = try await Page()
        #expect(!page.page.isInTheMenu)
        page.page.closeCard()
        #expect(page.page.card == nil && page.page.isInTheMenu)
        await page.page.load()
        #expect(page.page.card == nil && page.page.isInTheMenu)
        page.bank.offers { _, _ in .none }
        await page.page.load()
        #expect(!page.page.isInTheMenu)
    }

    @Test("the bar says where the save stands until all is stored, then how many lines are in the CV")
    func barLine() async throws {
        let page = try await Page()
        #expect(page.page.barLine == .progress(.noneTicked))
        await page.page.tick(try page.id("k1"))
        #expect(page.page.barLine == .saving(page.editor.saveStatus))
        await page.editor.saveNow()
        #expect(page.page.barLine == .progress(.inTheCV(1)))
    }

    // MARK: The sections

    @Test("each section shows a few lines first and counts the rest, until all are asked for")
    func aFewFirst() async throws {
        let page = try await Page()
        page.bank.offers { job, _ in
            CookLines.offer(CookLines.many(5, "s", in: .summary) + CookLines.duties(8, for: job)
                + CookLines.many(7, "k", in: .skills))
        }
        await page.page.load()
        #expect(page.page.sections.map(\.id) == [.summary, .experience, .skills] && !page.page.showsNothing)
        #expect(page.page.sections.map(\.curated.count) == [3, 6, 6])
        #expect(page.page.sections.map(\.more) == [2, 2, 1])
        #expect(page.page.sections.map(\.total) == [5, 8, 7])
        page.page.showAll(.experience)
        #expect(page.page.sections.map(\.curated.count) == [3, 8, 6])
        #expect(page.page.sections.map(\.more) == [2, 0, 1])
        await page.page.tick(try page.id("s5"))
        #expect(page.page.sections.map(\.inTheCV) == [1, 0, 0], "a ticked line counts while it is not shown")
    }

    @Test("the lines of the public databases come after the curated ones, under a heading only where both are")
    func openLines() async throws {
        let page = try await Page()
        page.bank.offers { _, _ in
            CookLines.offer(CookLines.many(2, "o", in: .summary).map { ($0, CookLines.onet) }
                + CookLines.many(1, "s", in: .summary).map { ($0, CookLines.source) }
                + CookLines.many(1, "k", in: .skills).map { ($0, CookLines.esco) })
        }
        await page.page.load()
        let summary = try #require(page.page.sections.first), skills = try #require(page.page.sections.last)
        #expect(summary.curated.map(\.id) == [try page.id("s1")])
        #expect(summary.open.map(\.id) == [try page.id("o1"), try page.id("o2")])
        #expect(summary.headsTheOpenLines && !skills.headsTheOpenLines)
        #expect(page.page.hasCuratedLines && page.page.hasMachineTranslations)
        #expect(page.page.credits == [.esco, .onet])
    }

    @Test("a ticked line that is offered no more stays in sight, before the many lines of the public databases")
    func withdrawnLineStaysInSight() async throws {
        let page = try await Page()
        page.bank.offers { _, _ in CookLines.offer(CookLines.many(1, "s", in: .summary)) }
        await page.page.load()
        await page.page.tick(try page.id("s1"))
        page.bank.offers { _, _ in CookLines.offer(CookLines.many(5, "o", in: .summary), from: CookLines.esco) }
        await page.page.load()
        let summary = try #require(page.page.sections.first)
        #expect(page.page.rows.last?.id == (try page.id("s1")), "the CV lists it last")
        #expect(summary.curated.map(\.id) == [try page.id("s1")])
        #expect(summary.open.count == 2 && summary.more == 3)
    }

    @Test("a trade with open lines only shows fewer at first")
    func openLinesOnly() async throws {
        let page = try await Page()
        page.bank.offers { job, _ in
            CookLines.offer(CookLines.duties(8, for: job) + CookLines.many(5, "k", in: .skills),
                            from: CookLines.esco)
        }
        await page.page.load()
        #expect(page.page.sections.map(\.open.count) == [4, 3])
        #expect(!page.page.hasCuratedLines && !page.page.hasMachineTranslations)
    }

    @Test("curated lines alone credit no database")
    func noCredits() async throws {
        #expect(try await Page().page.credits.isEmpty)
    }

    // MARK: The jobs

    @Test("with no job the section of the jobs asks for one, and adding it goes back to the form with the new job")
    func addAJob() async throws {
        let page = try await Page(jobs: [])
        let section = try #require(page.page.sections.first { $0.id == .experience })
        #expect(page.page.needsAJob && section.total == 0)
        page.page.open()
        #expect(page.editor.pages == [.readyLines])
        let before = page.page.occasion
        page.page.addJob()
        #expect(page.editor.pages.isEmpty && page.editor.content.experiences.count == 1)
        #expect(page.page.occasion != before, "the lines are read again for the job")
        await page.page.load()
        #expect(!page.page.needsAJob)
    }

    @Test("a job goes by its company, with the role where two share it, or by the role alone")
    func jobNames() async throws {
        let jobs = [Experience(role: "Aiuto cuoca", company: "Mensa"), Experience(role: "Cuoca", company: "Mensa"),
                    Experience(role: "Cameriera", company: ""), Experience(role: "Cuoca", company: "Trattoria")]
        let page = try await Page(jobs: jobs)
        #expect(page.page.jobs.map(\.name) == ["Aiuto cuoca, Mensa", "Cuoca, Mensa", "Cameriera", "Trattoria"])
        page.editor.addRow(to: .experiences)
        #expect(page.page.jobs.first?.name == nil)
        #expect(page.page.jobs.allSatisfy { $0.years == nil })
    }

    @Test("two jobs with the same role and company are told apart by their years, in the menu and in the note")
    func jobsThatReadAlike() async throws {
        func job(_ company: String, _ start: Int, _ end: Int) throws -> Experience {
            let start = try #require(PartialDate(year: start)), end = try #require(PartialDate(year: end))
            return Experience(role: "Cuoca", company: company, period: Period(start: start, end: .date(end)))
        }
        let page = try await Page(
            jobs: [try job("Mensa", 2012, 2014), try job("Mensa", 2017, 2020), try job("Trattoria", 2015, 2016)])
        #expect(page.page.jobs.map(\.name) == ["Cuoca, Mensa", "Cuoca, Mensa", "Trattoria"])
        #expect(page.page.jobs.map(\.years)
            == [.span(from: "2012", to: "2014"), .span(from: "2017", to: "2020"), nil])
        await page.page.tick(try page.id("d1"))
        await page.page.pickJob(page.page.jobs[0].id)
        let other = try #require(try page.page.otherJob(of: page.row("d1")))
        #expect(other.title == ["Cuoca", "Mensa"] && other.years == .span(from: "2017", to: "2020"))
    }

    @Test("a line in the CV under another job than the picked one says which, and a tap still takes it out")
    func otherJob() async throws {
        let page = try await Page()
        let jobs = page.page.jobs.map(\.id), duty = try page.id("d1")
        #expect(page.page.job == jobs[1])
        await page.page.tick(duty)
        #expect(try page.page.otherJob(of: page.row("d1")) == nil, "it is under the picked job")
        await page.page.pickJob(jobs[0])
        #expect(try page.page.otherJob(of: page.row("d1"))
            == EntrySummary(title: ["Cuoca", "Trattoria"]), "its years are not needed to tell it")
        #expect(try page.page.otherJob(of: page.row("p1")) == nil, "the summary is of no job")
        await page.page.tap(duty)
        #expect(try page.row("d1").standing == .offered && page.page.otherJob(of: page.row("d1")) == nil)
        #expect(page.editor.content.experiences.map(\.description) == ["", "Primi piatti."])
    }

    @Test("a duty that waits for its value under another job than the picked one says which, and goes in that one")
    func waitingDutyOfAnotherJob() async throws {
        let page = try await Page()
        let first = page.page.jobs[0].id
        page.bank.offers { job, _ in CookLines.offer(job.map { [CookLines.gappedDuty(job: $0)] } ?? []) }
        await page.page.load()
        await page.page.tap(try page.id("d2"))
        page.bank.offers { _, _ in CookLines.offer([LineProposal]()) }
        await page.page.pickJob(first)
        let duty = try page.row("d2")
        #expect(duty.standing == .waitsForValue && duty.place != .job(first))
        #expect(page.page.otherJob(of: duty)?.title == ["Cuoca", "Trattoria"])
        page.page.type("cento persone", in: "meals", of: duty.id)
        await page.page.putIn(duty.id)
        #expect(page.editor.content.experiences.map(\.description) == ["", "Primi piatti.\nPasti per cento persone."])
        #expect(try page.page.otherJob(of: page.row("d2"))?.title == ["Cuoca", "Trattoria"])
    }

    // MARK: The answer on a qualification

    /// A page of a person who told the coach `holds` on the food course, which `reserved` ask for, among `lines`, or
    /// the cook's.
    private func page(told holds: Bool, reserving reserved: [String] = ["p1", "k1"], among lines: [LineProposal]? = nil,
                      from source: ReadyLineSource = CookLines.source) async throws -> Page {
        let page = try await Page()
        let ids = Set(reserved.compactMap(LineID.init))
        page.bank.offers { job, told in
            let holds = told["haccp"] ?? holds, all = lines ?? CookLines.all(job: job)
            let answered = [
                QualificationAnswer(qualification: "haccp", holds: holds, isRequired: true, name: "Attestato HACCP")]
            return holds ? CookLines.offer(all, answered: answered, from: source)
                : CookLines.offer(
                    all.filter { !ids.contains($0.line.id) }, answered: answered, reserved: ids, from: source)
        }
        await page.page.load()
        return page
    }

    @Test("the answer given in the coach is on the page, and its question opens again alone; Back changes nothing")
    func answerGiven() async throws {
        let page = try await page(told: false)
        let answer = try #require(page.page.answers.first)
        #expect(page.page.answers == [
            ReadyLinesAnswer(id: "haccp", holds: false, isRequired: true, toCheck: 0, skillToCheck: nil),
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
        await page.page.tick(try page.id("d1"))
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
        await page.page.tick(try page.id("d1"))
        await page.page.answer("haccp", holds: false)
        #expect(page.page.answers == [
            ReadyLinesAnswer(id: "haccp", holds: false, isRequired: true, toCheck: 1, skillToCheck: nil),
        ])
        #expect(page.skills.contains("Gestione delle scorte"))
        #expect(page.page.undoable == nil, "a new answer takes the place of the undo before it")
        await page.page.answer("haccp", holds: true)
        #expect(page.page.answers == [
            ReadyLinesAnswer(id: "haccp", holds: true, isRequired: true, toCheck: 0, skillToCheck: nil),
        ])
        await page.page.answer("haccp", holds: false)
        await page.page.untick(try page.id("k1"))
        #expect(page.page.answers.map(\.toCheck) == [0])
    }

    @Test("after a no the skill that names the qualification is told as the CV has it, until it changes or goes")
    func skillToCheck() async throws {
        let page = try await page(told: true)
        page.editor.content.skills[0].name = " attestato haccp "
        #expect(page.page.answers.map(\.skillToCheck) == [nil], "The person holds it")

        await page.page.answer("haccp", holds: false)
        #expect(page.page.answers.map(\.skillToCheck) == ["attestato haccp"])
        #expect(page.page.answers.map(\.toCheck) == [0], "It stands alone, with no phrase to check")
        #expect(page.editor.content.skills.count == 1, "The app removes nothing by itself")

        page.editor.content.skills[0].name = "Attestato HACCP scaduto"
        #expect(page.page.answers.map(\.skillToCheck) == [nil])
        page.editor.content.skills[0].name = "Attestato HACCP"
        #expect(page.page.answers.map(\.skillToCheck) == ["Attestato HACCP"])
        page.editor.content.skills.removeLast()
        #expect(page.page.answers.map(\.skillToCheck) == [nil])
    }

    /// The lines a section of `page` shows, by their ids, in order.
    private func shown(_ section: ReadyLinesSection.Kind, of page: Page) -> [String] {
        let shown = page.page.sections.first { $0.id == section }.map { $0.curated + $0.open } ?? []
        return shown.map(\.id.line.value)
    }

    @Test("a line the warning counts comes first in its section, ticked, a skill too, and the count of the rest holds")
    func lineToCheckComesFirst() async throws {
        let page = try await page(told: true, reserving: ["s4", "k8"],
                                  among: CookLines.many(6, "s", in: .summary) + CookLines.many(9, "k", in: .skills))
        await page.page.tick(try page.id("s4"))
        await page.page.tick(try page.id("k8"))
        #expect(shown(.summary, of: page) == ["s1", "s2", "s3"], "a tick moves nothing")
        await page.page.answer("haccp", holds: false)
        #expect(page.page.answers.map(\.toCheck) == [2])
        #expect(shown(.summary, of: page) == ["s4", "s1", "s2"])
        #expect(shown(.skills, of: page) == ["k8", "k1", "k2", "k3", "k4", "k5"])
        #expect(page.page.sections.map { $0.curated.first?.standing } == [.inTheCV, .inTheCV])
        #expect(page.page.sections.map(\.more) == [3, 3] && page.page.sections.map(\.total) == [6, 9])
    }

    @Test("the lines the warning counts all show, also when they are more than a section shows at first")
    func manyLinesToCheck() async throws {
        let page = try await page(told: true, reserving: ["s2", "s4", "s5", "s6"],
                                  among: CookLines.many(7, "s", in: .summary))
        for line in ["s6", "s2", "s5", "s4"] { await page.page.tick(try page.id(line)) }
        await page.page.answer("haccp", holds: false)
        #expect(page.page.answers.map(\.toCheck) == [4])
        #expect(shown(.summary, of: page) == ["s2", "s4", "s5", "s6"])
        #expect(page.page.sections.map(\.more) == [3])
        await page.page.untick(try page.id("s4"))
        #expect(shown(.summary, of: page) == ["s2", "s5", "s6"] && page.page.sections.map(\.more) == [3])
        await page.page.undo()
        #expect(shown(.summary, of: page) == ["s2", "s4", "s5", "s6"], "it comes back where it was")
        page.page.showAll(.summary)
        #expect(shown(.summary, of: page) == ["s2", "s4", "s5", "s6", "s1", "s3", "s7"])
        #expect(page.page.sections.map(\.more) == [0])
    }

    @Test("undoing a no, and a yes after a no, put the lines back in their order")
    func orderAfterTheNo() async throws {
        let page = try await page(told: true, reserving: ["p2", "s4"],
                                  among: CookLines.many(5, "s", in: .summary) + [CookLines.twoGaps])
        await page.page.tick(try page.id("s4"))
        await page.page.tick(try page.id("p2"))
        await page.page.answer("haccp", holds: false)
        #expect(shown(.summary, of: page) == ["s4", "s1", "s2"] && page.page.undoable == .letGo(1))
        await page.page.undo()
        #expect(shown(.summary, of: page) == ["s1", "s2", "s3"] && page.page.sections.map(\.more) == [3])
        #expect(page.page.firstWaiting == (try page.id("p2")))
        await page.page.answer("haccp", holds: false)
        #expect(shown(.summary, of: page) == ["s4", "s1", "s2"])
        await page.page.answer("haccp", holds: true)
        #expect(shown(.summary, of: page) == ["s1", "s2", "s3"] && page.page.sections.map(\.more) == [3])
    }

    @Test("a line that waits and asks for what the person lacks stands with those to check, and stays there once in")
    func waitingLineDoesNotJump() async throws {
        let page = try await page(told: true, reserving: ["p2", "s1"],
                                  among: CookLines.many(5, "s", in: .summary) + [CookLines.twoGaps])
        let waiting = try page.id("p2")
        await page.page.tick(try page.id("s1"))
        await page.page.tick(waiting)
        page.bank.answersElsewhere("haccp", holds: false)
        await page.page.load()
        #expect(page.page.answers.map(\.toCheck) == [1] && page.page.firstWaiting == waiting)
        #expect(shown(.summary, of: page) == ["p2", "s1", "s2"])
        page.page.type("4", in: "years", of: waiting)
        page.page.type("Osteria", in: "employer", of: waiting)
        await page.page.putIn(waiting)
        #expect(page.page.answers.map(\.toCheck) == [2])
        #expect(shown(.summary, of: page) == ["p2", "s1", "s2"], "it stays where it is")
    }

    @Test("taking a line to check out of the CV hides none of the lines of the public databases under it")
    func uncheckedLineOverOpenOnes() async throws {
        let page = try await page(told: true, reserving: ["k7"], among: CookLines.many(7, "k", in: .skills),
                                  from: CookLines.esco)
        await page.page.tick(try page.id("k7"))
        await page.page.answer("haccp", holds: false)
        #expect(shown(.skills, of: page) == ["k7", "k1", "k2"])
        await page.page.untick(try page.id("k7"))
        #expect(shown(.skills, of: page) == ["k1", "k2", "k3"])
    }

    @Test("undoing a no brings back the waiting lines and the answer given in the coach, and keeps that one")
    func undoOfTheCoachsYes() async throws {
        let page = try await page(told: true)
        await page.page.tick(try page.id("p1"))
        await page.page.answer("haccp", holds: false)
        #expect(page.page.undoable == .letGo(1) && page.page.firstWaiting == nil)
        await page.page.undo()
        #expect(page.page.answers.map(\.holds) == [true])
        #expect(try page.row("p1").standing == .waitsForValue)
        #expect(page.bank.kept == [["haccp": false], ["haccp": true]])
    }

    @Test("a yes after a no leaves nothing to undo, so that no older answer comes back")
    func newAnswerReplacesTheUndo() async throws {
        let page = try await page(told: true)
        await page.page.tick(try page.id("p1"))
        await page.page.answer("haccp", holds: false)
        await page.page.answer("haccp", holds: true)
        #expect(page.page.undoable == nil)
        await page.page.undo()
        #expect(page.page.answers.map(\.holds) == [true])
    }

    @Test("a no is kept beside the CV before the lines that wait leave the CV")
    func noKeptFirst() async throws {
        let page = try await page(told: true)
        await page.page.tick(try page.id("p1"))
        await page.editor.saveNow()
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
        await page.page.tick(try page.id("d1"))
        await page.page.answer("haccp", holds: false)
        await page.editor.saveNow()
        #expect(page.editor.saveStatus == .conflict && page.bank.kept == [["haccp": false]])
    }

    @Test("a no that cannot be kept changes nothing and shows as not saved, until the person goes on or answers again")
    func noNotKept() async throws {
        let page = try await page(told: true)
        let line = try page.id("p1")
        await page.page.tick(line)
        let undoable = page.page.undoable
        page.bank.failsToKeep.withLock { $0 = true }
        await page.page.answer("haccp", holds: false)
        await page.editor.saveNow()
        #expect(page.page.answers.map(\.holds) == [true] && page.bank.kept.isEmpty)
        #expect(page.page.firstWaiting == line && page.page.undoable == undoable)
        #expect(page.page.barLine == .saving(.failed))
        page.bank.failsToKeep.withLock { $0 = false }
        await page.page.tick(try page.id("d1"))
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
        await page.page.tick(try page.id("d1"))
        await page.editor.saveNow()
        #expect(page.bank.kept == [["haccp": true]])
        #expect(page.page.barLine == .progress(.inTheCV(1)))
    }

    @Test("a read that ends while a no is being kept does not use it up: the lines that wait still go")
    func readInFlightBeforeANo() async throws {
        let page = try await page(told: true)
        await page.page.tick(try page.id("p1"))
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
        await page.page.tick(try page.id("d1"))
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
        let page = try await page(told: true)
        await page.page.tick(try page.id("p1"))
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
        await page.page.tick(try page.id("d1"))
        await page.page.answer("haccp", holds: true)
        #expect(page.editor.saveStatus == .conflict && page.bank.kept.isEmpty)
        #expect(page.page.answers.map(\.holds) == [true])
        await page.editor.reload()
        await page.page.load()
        #expect(page.bank.kept == [["haccp": true]])
    }

    @Test("a no with no close trade leaves no card, and the menu leads to the answer, also once the CV is opened again")
    func noWithoutACloseTrade() async throws {
        let page = try await page(told: true, reserving: ["p1", "d1", "k1"])
        await page.page.answer("haccp", holds: false)
        #expect(page.page.hasNoLines && !page.page.showsNothing && page.page.answers.count == 1)
        #expect(page.page.card == nil && page.page.isInTheMenu)
        let again = ReadyLinesViewModel(editor: await page.world.editor(on: page.stored), offering: page.bank)
        #expect(!again.isInTheMenu, "The answers are not read yet")
        await again.load()
        #expect(again.card == nil && again.isInTheMenu && again.answers.map(\.holds) == [false])
        await again.answer("haccp", holds: true)
        #expect(again.card != nil && !again.isInTheMenu)
    }

    @Test("a CV put in another language has no card, and its page is in the menu with the lines it has and the warning")
    func anotherLanguage() async throws {
        let page = try await Page()
        let needy = Set([try page.id("k1").line])
        page.bank.offers { job, _ in
            CookLines.offer(CookLines.all(job: job).filter { !needy.contains($0.line.id) }, answered: [
                QualificationAnswer(qualification: "haccp", holds: false, isRequired: true, name: nil)], reserved: needy)
        }
        await page.page.tick(try page.id("k1"))
        await page.page.tick(try page.id("p1"))
        await page.page.load()
        #expect(page.page.card != nil && !page.page.isInTheMenu)
        let before = page.page.occasion

        await page.editor.setDocumentLanguage("en")
        #expect(page.page.occasion != before, "The view reads the lines again")
        page.bank.offers { _, _ in
            CookLines.offer([] as [LineProposal], answered: [
                QualificationAnswer(qualification: "haccp", holds: false, isRequired: true, name: nil)], reserved: needy,
                inAnotherLanguage: true)
        }
        await page.page.load()

        #expect(page.bank.asked.last?.language == "en")
        #expect(page.page.card == nil && page.page.isInTheMenu)
        #expect(page.standings == [.waitsForValue, .inTheCV])
        #expect(page.page.answers.map(\.toCheck) == [1])
        await page.page.fill("years", of: try page.id("p1"), with: "4")
        await page.page.tick(try page.id("p1"))
        #expect(page.standings == [.inTheCV, .inTheCV] && page.page.count.waiting == 0)
    }

    // MARK: A line with a gap

    @Test("a line with a gap goes in the CV once its value is written, as one change that undo takes back")
    func fillTheGap() async throws {
        let page = try await Page()
        let line = try page.id("p1")
        await page.page.tap(line)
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
        let page = try await Page()
        page.bank.offers { _, _ in CookLines.offer([CookLines.twoGaps]) }
        await page.page.load()
        let line = try page.id("p2")
        await page.page.tap(line)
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
        let page = try await Page()
        page.bank.offers { job, _ in CookLines.offer(CookLines.all(job: job) + [CookLines.twoGaps]) }
        await page.page.load()
        let first = try page.id("p1"), second = try page.id("p2")
        page.page.type("4", in: "years", of: first)
        #expect(page.page.typed("years", of: second).isEmpty)
        page.page.type("7", in: "years", of: second)
        #expect(page.page.typed("years", of: first) == "4")
    }

    @Test("after an undo VoiceOver goes to the line that changed where it is on the screen, else to the title")
    func spotAfterUndo() async throws {
        let page = try await Page()
        page.bank.offers { _, _ in CookLines.offer(CookLines.many(5, "s", in: .summary)) }
        await page.page.load()
        let shown = try page.id("s1"), behind = try page.id("s5")
        await page.page.tick(shown)
        let undone = await page.page.undo()
        #expect(undone == [shown])
        #expect(page.page.spot(afterUndoing: undone, onScreen: [shown]) == .line(shown))
        #expect(page.page.spot(afterUndoing: undone, onScreen: [behind]) == .title, "it is scrolled away")
        #expect(page.page.spot(afterUndoing: [behind], onScreen: [behind]) == .title, "the page does not list it")
        #expect(page.page.spot(afterUndoing: [behind, shown], onScreen: [behind, shown]) == .line(shown))
        let nothing = await page.page.undo()
        #expect(nothing.isEmpty)
    }

    @Test("only a skill with no value to write shows as a chip")
    func chips() async throws {
        let page = try await Page()
        #expect(try page.row("k1").showsAsAChip)
        #expect(try !page.row("p1").showsAsAChip)
        page.bank.offers { _, _ in CookLines.offer([CookLines.gappedSkill]) }
        await page.page.load()
        #expect(page.page.rows.count == 1 && !page.page.rows[0].showsAsAChip)
    }

    @Test("the gap of a number keeps the noun that follows the number, so that the line reads as it will in the CV")
    func nounOfANumber() async throws {
        let page = try await Page()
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

    @Test("the export's notice closes the sheet and leads to the first line that waits, in a section shown whole")
    func review() async throws {
        let bank = OfferingFake()
        bank.offers { _, _ in
            CookLines.offer(CookLines.many(4, "s", in: .summary) + [CookLines.twoGaps, CookLines.gappedSkill])
        }
        let world = Editing()
        let shell = world.shell(bank: bank)
        #expect(shell.readyLines == nil)
        _ = shell.open(.stored(CVReference(id: try await world.storedCV().id)))
        let editor = try #require(shell.editor), lines = try #require(shell.readyLines)
        await editor.load()
        await lines.load()
        let line = ReadyLineID(line: try #require(LineID("p2")))
        await lines.tap(ReadyLineID(line: try #require(LineID("k9"))))
        await lines.tap(line)
        shell.openExport()
        #expect(shell.exportSheet != nil && editor.exportSnapshot()?.linesWaiting == 2)
        shell.review(.readyLines(2))
        #expect(shell.exportSheet == nil && editor.pages == [.readyLines])
        #expect(lines.lineToShow == line)
        #expect(lines.sections.first?.curated.contains { $0.id == line } == true)
        lines.lineWasShown()
        #expect(lines.lineToShow == nil)
        _ = shell.deselect()
        #expect(shell.readyLines == nil)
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
