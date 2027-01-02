import Testing
import PrestoCVDomain
@testable import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// The phrases to copy, on the page of the phrases and beside the description of a job (#1070, ADR 0053).
@MainActor
@Suite("#1070 · the phrases to copy")
struct PhraseExamplesViewModelTests {
    /// The page beside a CV, whose trade has `profile` and `duties` phrases.
    private func page(profile: Int = 5, duties: Int = 17, jobs: [Experience]? = nil) async throws -> Page {
        let page = try await Page(jobs: jobs)
        page.bank.offers { _ in
            CookLines.offer(examples: CookLines.examples(profile, .profile) + CookLines.examples(duties, .duties))
        }
        await page.page.load()
        return page
    }

    private func texts(_ list: ExampleList?) -> [String]? { list?.rows.map(\.text) }

    // MARK: What is shown

    @Test("the page shows two phrases of the profile and three of the duties, and counts the rest until asked for all")
    func onThePage() async throws {
        let examples = try await page().page.examples
        #expect(texts(examples.list(in: .profile)) == ["Frase p1.", "Frase p2."])
        #expect(examples.list(in: .profile)?.more == 3)
        #expect(texts(examples.list(in: .duties)) == ["Frase d1.", "Frase d2.", "Frase d3."])
        #expect(examples.list(in: .duties)?.more == 14)
        examples.showAll(in: .duties)
        #expect(examples.list(in: .duties)?.rows.count == 17 && examples.list(in: .duties)?.more == 0)
        #expect(examples.list(in: .profile)?.more == 3)
    }

    @Test("each job shows three duties first, and all where the person asks, also a job just added")
    func besideAJob() async throws {
        let page = try await page(), examples = page.page.examples
        page.editor.addRow(to: .experiences)
        let jobs = page.editor.content.experiences.map(\.id)
        try #require(jobs.count == 3)
        #expect(jobs.map { examples.list(in: .job($0))?.rows.count } == [3, 3, 3])
        examples.showAll(in: .job(jobs[1]))
        #expect(jobs.map { examples.list(in: .job($0))?.rows.count } == [3, 17, 3])
        #expect(jobs.map { examples.list(in: .job($0))?.more } == [14, 0, 14])
        #expect(examples.list(in: .duties)?.more == 14)
    }

    @Test("one phrase left over shows at once", arguments: [(3, 3, 0), (4, 4, 0), (5, 3, 2)])
    func oneLeftOver(duties: Int, shown: Int, more: Int) async throws {
        let page = try await page(profile: duties - 1, duties: duties)
        let job = try #require(page.editor.content.experiences.first?.id)
        for place in [PhraseExamplesViewModel.Place.duties, .job(job)] {
            #expect(page.page.examples.list(in: place)?.rows.count == shown)
            #expect(page.page.examples.list(in: place)?.more == more)
        }
        #expect(page.page.examples.list(in: .profile)?.more == more)
    }

    @Test("a place with no phrase shows no section, and neither does a trade the bank has nothing for any more")
    func nothing() async throws {
        let page = try await page(duties: 1), examples = page.page.examples
        #expect(examples.list(in: .duties)?.rows.count == 1 && !examples.isEmpty)
        page.bank.offers { _ in CookLines.offer(examples: CookLines.examples(1, .profile)) }
        await page.page.load()
        let job = try #require(page.editor.content.experiences.first?.id)
        #expect(examples.list(in: .duties) == nil && examples.list(in: .job(job)) == nil)
        #expect(examples.list(in: .profile)?.rows.count == 1)
        page.bank.offers { _ in .none }
        await page.page.load()
        #expect(examples.list(in: .profile) == nil && examples.isEmpty)
    }

    // MARK: Copying

    @Test("a tap copies the exact text, and the CV, its store and the pages stay as they are")
    func copying() async throws {
        let page = try await page(), examples = page.page.examples
        let before = page.editor.content
        examples.copy(try page.id("d2"))
        #expect(page.clipboard.copied == ["Frase d2."])
        #expect(page.editor.content == before && page.editor.pages.isEmpty)
        #expect(try await page.inStore() == page.stored)
        #expect(page.world.editing.writeCount == 0 && page.page.undoable == nil)
    }

    @Test("the phrase copied says so wherever it shows, until another one is copied")
    func copiedState() async throws {
        let page = try await page(), examples = page.page.examples
        let job = try #require(page.editor.content.experiences.first?.id)
        func copied() -> [String] {
            [.profile, .duties, .job(job)].flatMap { examples.list(in: $0)?.rows ?? [] }.filter(\.isCopied).map(\.text)
        }
        #expect(copied().isEmpty)
        examples.copy(try page.id("d1"))
        #expect(copied() == ["Frase d1.", "Frase d1."])
        await page.page.load()
        #expect(copied() == ["Frase d1.", "Frase d1."], "a new read of the lines takes nothing back")
        examples.copy(try page.id("p2"))
        #expect(copied() == ["Frase p2."])
    }

    @Test("each copy is told, with the field to paste it in, also the same phrase again")
    func eachCopyIsTold() async throws {
        let page = try await page(), examples = page.page.examples
        #expect(examples.lastCopy == nil)
        examples.copy(try page.id("d1"))
        let first = try #require(examples.lastCopy)
        #expect(first.field == .description)
        examples.copy(try page.id("d1"))
        #expect(examples.lastCopy != nil && examples.lastCopy != first)
        examples.copy(try page.id("p1"))
        #expect(examples.lastCopy?.field == .profile)
        #expect(examples.list(in: .profile)?.rows.map(\.field) == [.profile, .profile])
        #expect(page.clipboard.copied == ["Frase d1.", "Frase d1.", "Frase p1."])
    }

    // MARK: In the form of an iPad or a Mac

    @Test("the examples of a job are open at first only if its description is empty, and stay so as it fills")
    func openInTheForm() async throws {
        let page = try await page(), examples = page.page.examples
        let jobs = page.editor.content.experiences.map(\.id)
        for job in jobs { examples.jobAppeared(job) }
        #expect(jobs.map(examples.areOpen) == [true, false])
        page.editor.content.experiences[0].description = "Ho cucinato."
        page.editor.content.experiences[1].description = ""
        for job in jobs { examples.jobAppeared(job) }
        #expect(jobs.map(examples.areOpen) == [true, false], "the form scrolled back to them")
        examples.setOpen(false, for: jobs[0])
        examples.setOpen(true, for: jobs[1])
        for job in jobs { examples.jobAppeared(job) }
        #expect(jobs.map(examples.areOpen) == [false, true])
    }

    @Test("a description of spaces alone is empty")
    func blankDescription() async throws {
        let page = try await page(jobs: [Experience(role: "Cuoca", company: "Mensa")])
        page.editor.content.experiences[0].description = " \n"
        let job = page.editor.content.experiences[0].id
        page.page.examples.jobAppeared(job)
        #expect(page.page.examples.areOpen(for: job))
    }
}
