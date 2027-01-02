import PrestoCVCoreTestSupport
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCoach

/// What the coach's chat tells of a change before it is taken, in a chat whose CV already changed language: the answers
/// left out and those that stay in another language.
@MainActor
@Suite("What the coach's chat tells of a change")
struct CoachChangeNoticeTests {
    private static let languages = ["it", "en", "fr", "de"].map {
        CoachLanguage(language: .preferred([$0]), country: nil)
    }
    private static let cook = TradeEntry(
        trade: "cook", names: TradeNames(shown: "Cook", aliases: []), isCurated: true)
    private static let baker = TradeEntry(
        trade: "baker", names: TradeNames(shown: "Baker", aliases: []), isCurated: true)

    private let coach = CoachFake()

    /// A chat for a CV in English taken up again, with these answers; every other question was skipped. English alone
    /// has trades.
    private func chat(
        over script: Script = .withoutForm(searchedFor: "", languages: CoachFake.languages),
        answers: [QuestionID: Answer],
        leftIn: [QuestionID: [String: DocumentLanguage]] = [:]
    ) async throws -> CoachChatViewModel {
        let kept = try CoachFake.session(over: script, answers: answers, leftIn: leftIn)
        coach.kept.withLock { $0 = kept }
        let chat = CoachChatViewModel(
            coach: coach, language: .preferred(["en"]), languages: Self.languages,
            makeTrades: { TradesFake($0.tag == "en" ? [Self.cook, Self.baker] : []) },
            words: { "\($1.tag)<\($0)>" }, ready: {}, clock: ManualClock(), pause: .seconds(1))
        await chat.load()
        return chat
    }

    private func changeCV(of chat: CoachChatViewModel, to tag: String) async throws {
        chat.changeLanguage()
        chat.pick(try #require(Self.languages.first { $0.language.tag == tag }))
        try await #require(chat.translating).value
    }

    private func changeTrade(of chat: CoachChatViewModel, to name: String) async throws {
        chat.changeTrade()
        await chat.looking?.value
        let search = try #require(chat.trades)
        await waitUntil("the trades") { search.state != .reading }
        search.pick(try #require(search.rows.first { $0.name == name }))
    }

    @Test("The answers that stay are told by language, that of the most first and then by its code")
    func severalLanguages() async throws {
        let chat = try await chat(
            answers: [
                .roleForm: .text("Giostraia"), .jobTasks: .text("Biglietti"), .jobTools: .text("Kasse"),
                .jobResult: .text("No queues"),
            ],
            leftIn: [
                .roleForm: ["Giostraia": .italian], .jobTasks: ["Biglietti": .italian], .jobTools: ["Kasse": .german],
            ])

        try await changeCV(of: chat, to: "fr")

        #expect(chat.notice == CoachChangeNotice(
            leavesOut: 0, staying: [.init("it", 2), .init("de", 1), .init("en", 1)],
            language: .preferred(["fr"])))
    }

    @Test("One notice tells both the answers left out and those that stay")
    func bothAtOnce() async throws {
        let chat = try await chat(
            over: Script(trade: Self.cook, languages: CoachFake.languages),
            answers: [.roleForm: .ownWords("Fry cook"), .jobTasks: .text("Frying")])

        try await changeCV(of: chat, to: "fr")

        #expect(chat.notice == CoachChangeNotice(
            leavesOut: 1, staying: [.init("en", 1)], language: .preferred(["fr"])))
    }

    @Test("Another trade tells nothing of the answers already left in another language", arguments: [true, false])
    func anotherTrade(namesTheJob: Bool) async throws {
        var answers: [QuestionID: Answer] = [.jobTasks: .text("Friggere")]
        if namesTheJob { answers[.roleForm] = .choice(.roleName(.shown)) }
        let chat = try await chat(
            over: Script(trade: Self.cook, languages: CoachFake.languages), answers: answers,
            leftIn: [.jobTasks: ["Friggere": .italian]])

        try await changeTrade(of: chat, to: "Baker")

        if namesTheJob {
            #expect(chat.notice == CoachChangeNotice(leavesOut: 1, staying: [], language: .preferred(["en"])))
        } else {
            #expect(chat.notice == nil && chat.trade == .words("Baker"))
        }
    }

    @Test("An answer changed tells only what it leaves out, and says it again when it is sent again")
    func anAnswer() async throws {
        let chat = try await chat(
            answers: [
                .jobTasks: .text("Friggere"), .earlierJobs: .yes, .earlierJob(1, .company): .text("Hotel Miramare"),
            ],
            leftIn: [.jobTasks: ["Friggere": .italian]])
        #expect(chat.warning == nil)

        try chat.change("coach.question.earlierJobs")
        chat.answer(yes: false)
        #expect(chat.notice == CoachChangeNotice(leavesOut: 1, staying: [], language: .preferred(["en"])))
        let first = try #require(chat.warning)
        chat.answer(yes: false)
        #expect(try #require(chat.warning) != first)

        chat.cancelChange()
        #expect(chat.warning == nil)
    }
}
