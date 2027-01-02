import Observation
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach

@MainActor
@Suite("What a change does to the answers of the coach's chat")
struct CoachChangeWarningTests {
    private static let nurse = TradeEntry(
        trade: "nurse", names: TradeNames(shown: "Registered nurse", aliases: []), isCurated: true,
        needs: ["nursing-degree"], qualifications: ["bls-d"],
        close: CloseTrade(names: TradeNames(shown: "Carer", aliases: []), qualifications: []))
    /// The same trade in a language where it needs no degree, so that nobody is asked for a job in its place.
    private static let freeNurse = TradeEntry(
        trade: "nurse", names: TradeNames(shown: "Nurse", aliases: []), isCurated: true, qualifications: ["bls-d"])
    private static let cook = TradeEntry(
        trade: "cook", names: TradeNames(shown: "Cook", aliases: []), isCurated: true)

    private let coach = CoachFake()
    private let warning = CoachChangeWarning()

    /// A session of a CV in English, with no trade when none is given.
    private func session(
        of trade: TradeEntry? = nil, answers: [QuestionID: Answer],
        leftIn: [QuestionID: [String: DocumentLanguage]] = [:]
    ) throws -> PendingCoachSession {
        let script = trade.map { Script(trade: $0, languages: CoachFake.languages) }
            ?? .withoutForm(searchedFor: "", languages: CoachFake.languages)
        return try CoachFake.session(over: script, answers: answers, leftIn: leftIn)
    }

    private func moved(
        _ session: PendingCoachSession, to trade: TradeEntry?, in language: DocumentLanguage = .english
    ) -> PendingCoachSession {
        coach.changing(
            session, to: trade.map(CoachStart.trade) ?? .noTrade(searchedFor: ""), language: language,
            questions: .english)
    }

    private func changed(
        _ id: QuestionID, to answer: Answer, in session: PendingCoachSession
    ) throws -> PendingCoachSession {
        try coach.applying(.answer(answer), to: try coach.applying(.edit(id), to: session))
    }

    private static let earlierJob: [QuestionID: Answer] = [
        .earlierJobs: .yes, .earlierJob(1, .role): .text("Waiter"), .earlierJob(1, .company): .text("Hotel Miramare"),
    ]

    // MARK: An answer changed

    @Test("An answer that hides others is held, with how many it leaves out; those skipped are not counted")
    func answerThatHidesOthers() throws {
        let before = try session(answers: Self.earlierJob)
        let next = try changed(.earlierJobs, to: .no, in: before)

        #expect(warning.holds(next, withAnAnswerChangedFrom: before))

        #expect(warning.held == next)
        #expect(warning.notice == CoachChangeNotice(leavesOut: 2, staying: [], language: .preferred(["en"])))
    }

    @Test("An answer written again or taken back leaves nothing out, and is not held", arguments: ["Waitress", ""])
    func answerThatHidesNone(words: String) throws {
        let before = try session(answers: Self.earlierJob)
        let next = try changed(.earlierJob(1, .role), to: .text(words), in: before)

        #expect(!warning.holds(next, withAnAnswerChangedFrom: before))
        #expect(warning.held == nil && warning.notice == nil && warning.number == nil)
    }

    @Test("An end year that no longer fits is asked again, not left out")
    func answerAskedAgain() throws {
        let before = try session(answers: [.startYear: .text("2015"), .stillThere: .no, .endYear: .text("2018")])
        let next = try changed(.startYear, to: .text("2020"), in: before)
        #expect(!warning.holds(next, withAnAnswerChangedFrom: before))
    }

    // MARK: Another trade

    @Test("Another trade leaves out the job's name and what only the one before asks")
    func anotherTrade() throws {
        let before = try session(of: Self.nurse, answers: [
            .name: .text("Marta Galli"), .roleForm: .choice(.roleName(.shown)), .flag("nursing-degree"): .yes,
        ])
        let next = moved(before, to: Self.cook)

        #expect(warning.holds(next, withOtherQuestionsThan: before))
        #expect(warning.held == next)
        #expect(warning.notice == CoachChangeNotice(leavesOut: 2, staying: [], language: .preferred(["en"])))
    }

    @Test("Another trade is not held for the answers already left in another language")
    func anotherTradeOverAnswersLeft() throws {
        let before = try session(
            of: Self.nurse, answers: [.jobTasks: .text("Turni")], leftIn: [.jobTasks: ["Turni": .italian]])
        let next = moved(before, to: Self.cook)
        #expect(!next.answersLeft.isEmpty)
        #expect(!warning.holds(next, withOtherQuestionsThan: before))
    }

    // MARK: Another language

    @Test("Another language tells the answers that stay, by language: the most first, then by its code")
    func answersThatStay() throws {
        let before = try session(
            answers: [
                .roleForm: .text("Giostraia"), .jobTasks: .text("Biglietti"), .jobTools: .text("Kasse"),
                .jobResult: .text("No queues"),
            ],
            leftIn: [
                .roleForm: ["Giostraia": .italian], .jobTasks: ["Biglietti": .italian], .jobTools: ["Kasse": .german],
            ])

        #expect(warning.holds(moved(before, to: nil, in: .french), withOtherQuestionsThan: before))
        #expect(warning.notice == CoachChangeNotice(
            leavesOut: 0, staying: [.init("it", 2), .init("de", 1), .init("en", 1)], language: .preferred(["fr"])))
    }

    @Test("Another language that touches no answer is not held")
    func nothingToTell() throws {
        let before = try session(answers: [.name: .text("Marta Galli"), .years: .text("5")])
        #expect(!warning.holds(moved(before, to: nil, in: .french), withOtherQuestionsThan: before))
    }

    @Test("A language without the trade leaves out the job in the person's own words, not a name picked", arguments: [
        (Answer.ownWords("Ward nurse"), 1), (.choice(.roleName(.shown)), 0),
    ])
    func jobAskedAgain(job: Answer, leavesOut: Int) throws {
        let before = try session(of: Self.cook, answers: [.roleForm: job])
        let isHeld = warning.holds(moved(before, to: nil, in: .french), withOtherQuestionsThan: before)
        #expect(isHeld == (leavesOut > 0))
        #expect((warning.notice?.leavesOut ?? 0) == leavesOut)
    }

    @Test("The name picked for who lacks the degree is left out only where the job is not asked again",
          arguments: [true, false])
    func jobWithoutTheDegree(asksTheJob: Bool) throws {
        let before = try session(of: Self.nurse, answers: [
            .roleForm: .choice(.roleName(.shown)), .flag("nursing-degree"): .no,
            .roleWithout: .choice(.roleName(.shown)),
        ])
        let next = moved(before, to: asksTheJob ? nil : Self.freeNurse, in: .french)

        #expect(warning.holds(next, withOtherQuestionsThan: before))
        // The degree, and that name where the job stays as it was
        #expect(warning.notice?.leavesOut == (asksTheJob ? 1 : 2))
    }

    // MARK: While one is held

    @Test("Let go, no change is held; the same one held again has another number")
    func letGo() throws {
        let before = try session(answers: Self.earlierJob)
        let next = try changed(.earlierJobs, to: .no, in: before)
        #expect(warning.holds(next, withAnAnswerChangedFrom: before))
        let first = try #require(warning.number)

        warning.letGo()
        #expect(warning.held == nil && warning.notice == nil && warning.number == nil)

        #expect(warning.holds(next, withAnAnswerChangedFrom: before))
        #expect(try #require(warning.number) != first)
    }

    @Test("Whoever shows the notice hears of it")
    func isObserved() async throws {
        let before = try session(answers: Self.earlierJob)
        let next = try changed(.earlierJobs, to: .no, in: before)
        await confirmation { heard in
            withObservationTracking { _ = warning.notice } onChange: { heard() }
            _ = warning.holds(next, withAnAnswerChangedFrom: before)
        }
    }
}
