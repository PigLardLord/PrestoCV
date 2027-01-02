import Foundation
import PrestoCVApplication
import PrestoCVCoreTestSupport
import PrestoCVDomain
import PrestoCVPresentation
import Testing
import TradeCVs
@testable import PrestoCVComposition

/// The phrases of the person's trade beside the CV the coach made of their answers (#720): from the composition a
/// launch makes, over the files the app bundles, to the card and the page of an App Store install.
@MainActor
@Suite("The phrases of the trade in a CV the coach made")
struct PhrasesOfTheCoachsCVTests {
    private let paths = CompositionTests.paths()

    private func shell(
        in market: Market, ids: any IDGenerator = SequentialIDGenerator()
    ) async throws -> (shell: ShellNavigationModel, list: CVListViewModel) {
        let counter = CompositionTests.CompileCounter()
        let composition = try CompositionTests.ready(await Composition.make(CompositionTests.inputs(
            paths, ids: ids, compileRules: CompositionTests.counting(counter),
            appLanguage: .preferred([market.languageTag]), region: String(market.rawValue.suffix(2)),
            makePhraseBanks: Composition.bundledPhraseBanks(logger:))))
        let screens = composition.screens
        let list = screens.makeCVList(untitled: "", barUntitled: "", barNewCV: "", numbered: { title, _ in title })
        let shell = screens.makeShell(
            list: list, firstRun: screens.makeFirstRun(), copyTitle: { $0 }, fileNamePattern: { _ in "%@" },
            coachWords: { key, _ in key }, languageComesBefore: { $0.tag < $1.tag },
            clipboard: NoClipboard(), support: supportStub)
        return (shell, list)
    }

    /// The page of the only CV in the store, in the app launched again.
    private func afterARelaunch(in market: Market) async throws -> ReadyLinesViewModel {
        let (shell, list) = try await shell(in: market)
        await list.load()
        #expect(list.rows.count == 1)
        shell.open(.stored(try #require(list.rows.first).reference))
        await shell.editor?.load()
        let page = try #require(shell.readyLines)
        await page.load()
        return page
    }

    /// The editor on the CV of a person of `trade` who answered the whole chat, with a yes to each qualification
    /// but `lacking`.
    private func madeByTheCoach(
        _ trade: String, in market: Market, lacking: Set<String> = []
    ) async throws -> ShellNavigationModel {
        let shell = try await shell(in: market).shell
        #expect(shell.showCoach() == .left)
        let chat = try #require(shell.coach)
        await chat.load()
        chat.pick(try #require(chat.languages.first))
        let search = try #require(chat.trades)
        while search.state == .reading { await Task.yield() }
        search.pick(try #require(search.rows.first { $0.id == trade }))
        var asked = 0
        while chat.status == .asking, let question = chat.question, asked < 60 {
            asked += 1
            switch question.input {
            case .field(let field):
                chat.text = question.key == "coach.question.years" ? "6" : Self.words(for: field)
                chat.sendText()
            case .yesNo:
                let flag = question.key.split(separator: ".").last.map(String.init) ?? ""
                chat.answer(yes: question.key.hasPrefix("coach.flag.") && !lacking.contains(flag))
            case .pick(let options): chat.pick(try #require(options.first))
            case .picks: chat.skip()
            }
            #expect(chat.problem == nil, "\(question.key)")
        }
        while chat.status == .finishing { await Task.yield() }
        #expect(chat.status == .finished)
        shell.coachStatusChanged()
        let editor = try #require(shell.editor)
        await editor.load()
        await shell.readyLines?.load()
        #expect(shell.readyLines?.card == nil, "Nothing is kept beside a CV that is not stored")
        await editor.saveNow()
        return shell
    }

    private static func words(for field: CoachField) -> String {
        switch field {
        case .name: "Vera Collaudo"
        case .digits: "2019"
        case .phone: "000 000 0000"
        case .email: "vera@example.com"
        case .words, .lines, .jobTitle, .company, .city: "Prova"
        }
    }

    /// The page once the lines of the trade are read.
    private func page(of shell: ShellNavigationModel) async throws -> ReadyLinesViewModel {
        let page = try #require(shell.readyLines)
        while page.card == nil, !Task.isCancelled { await Task.yield() }
        return page
    }

    @Test("A warehouse worker finds the phrases of the trade as soon as the CV is stored, and after a relaunch",
          .timeLimit(.minutes(1)))
    func warehouseWorker() async throws {
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let shell = try await madeByTheCoach("warehouse-worker", in: .italy)
        let page = try await page(of: shell)
        #expect(page.card == .phrases && page.rows.count > 10 && page.rows.allSatisfy { $0.place == .skills })
        #expect(page.hasCuratedLines)
        let duties = try #require(page.examples.list(in: .duties))
        #expect(duties.rows.count == 3 && duties.more > 1 && page.examples.list(in: .profile) != nil)
        #expect(page.answers.map(\.id) == ["forklift", "haccp"] && page.answers.allSatisfy(\.holds))

        let relaunched = try await afterARelaunch(in: .italy)
        #expect(relaunched.rows.map(\.id) == page.rows.map(\.id))
        #expect(relaunched.examples.list(in: .duties) == duties)
        #expect(relaunched.answers == page.answers)
    }

    @Test("A no in the coach keeps away the phrases that ask for it, and a yes on the page brings them and is kept",
          .timeLimit(.minutes(1)))
    func lackingAQualification() async throws {
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let shell = try await madeByTheCoach("healthcare-assistant", in: .italy, lacking: ["oss-qualification"])
        let page = try await page(of: shell)
        guard case .lines(let heading) = page.status else { Issue.record("no lines"); return }
        #expect(heading.isCloseTrade)
        let answer = try #require(page.answers.first)
        #expect(answer.id == "oss-qualification" && !answer.holds)
        func offered() -> [String] {
            page.examples.showAll(in: .duties)
            return page.examples.list(in: .duties)?.rows.map(\.text) ?? []
        }
        let before = offered()

        await page.answer(answer.id, holds: true)

        #expect(page.answers.first?.holds == true && offered() != before)
        #expect(try await afterARelaunch(in: .italy).answers.first?.holds == true)
    }

    @Test("A copy made in the list has the answers given to the coach", .timeLimit(.minutes(1)))
    func copy() async throws {
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        _ = try await page(of: madeByTheCoach("healthcare-assistant", in: .italy, lacking: ["oss-qualification"]))
        // The first launch took the first identifiers
        let (shell, list) = try await shell(in: .italy, ids: UUIDGenerator())
        await list.load()
        let copy = await list.duplicate(try #require(list.rows.first).reference, title: "Copia")
        shell.open(.stored(try #require(copy)))
        await shell.editor?.load()
        let page = try #require(shell.readyLines)
        await page.load()
        #expect(page.answers.first?.id == "oss-qualification" && page.answers.first?.holds == false)
    }

    @Test("The CV put in another language is offered no phrase, and in its own again it finds them all",
          .timeLimit(.minutes(1)))
    func anotherLanguage() async throws {
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let shell = try await madeByTheCoach("warehouse-worker", in: .italy), page = try await page(of: shell)
        let rows = page.rows.map(\.id), editor = try #require(shell.editor)
        // Each store of a coach's CV reads the lines again, and a read overtaken by a later one shows nothing
        await editor.setDocumentLanguage("en")
        await page.load()
        while page.card != nil, !Task.isCancelled { await Task.yield() }
        #expect(editor.documentLanguage == "en")
        #expect(page.card == nil && page.answers.map(\.id) == ["forklift", "haccp"])
        #expect(page.rows.isEmpty && page.examples.isEmpty)
        await editor.setDocumentLanguage("it")
        await page.load()
        #expect(try await self.page(of: shell).rows.map(\.id) == rows)
    }

    @Test("An iOS developer finds the phrases of the trade in English", .timeLimit(.minutes(1)))
    func developer() async throws {
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let page = try await page(of: madeByTheCoach("ios-developer", in: .unitedKingdom))
        #expect(page.card == .phrases && page.rows.count > 10 && page.hasCuratedLines && page.answers.isEmpty)
        let skill = try #require(page.rows.first)
        await page.tick(skill.id)
        #expect(try #require(page.rows.first { $0.id == skill.id }).standing == .inTheCV)
    }
}
