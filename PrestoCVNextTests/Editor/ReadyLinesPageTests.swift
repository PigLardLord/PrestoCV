#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import Testing
import UIKit

/// The phrases for the person's trade on the screen (#720), from the card of the editor: invented ones, which a launch
/// argument puts in place of the bank's. Which phrases show, what a tick changes and what a tap copies is tested on the
/// view models; here, that the screen shows it and its taps reach it.
@MainActor
@Suite("The page of the phrases for the person's trade", .keyboardToItself)
struct ReadyLinesPageTests {
    private static let foreman = #"{"role":"Foreman","company":"Venn Build","location":"","description":"","#
        + #""start":{"year":2015},"end":{"year":2019},"current":false}"#
    private static let mason = #"{"role":"Mason","company":"Oak Yard","location":"","description":"","#
        + #""start":{"year":2020},"current":true}"#
    private static let oneJob = SeededCV.foreman(holding: ["experiences": "[\(foreman)]"])
    /// The first job has a description, the second none.
    private static let twoJobs = SeededCV.foreman(holding: [
        "experiences": "[\(foreman.replacing(#""description":"""#, with: #""description":"Site work.""#)),\(mason)]",
    ])
    /// A CV of version 1.2, whose ticked phrase waits for its years.
    private static var toComplete: SeededCV {
        var cv = oneJob
        cv.hasAPhraseToComplete = true
        return cv
    }

    private let gapped = String(localized: "readyLines.gap.number") + " anni di esperienza nei magazzini."
    private let duty = "Ricevo la merce e controllo i documenti di trasporto."
    private let skill = "Imballaggio"
    private let examples = String(localized: "readyLines.examples.title")
    private let copied = String(localized: "readyLines.examples.copied.description")
    private let offered = String(localized: "readyLines.standing.offered")
    private let waiting = String(localized: "readyLines.standing.waiting")
    private let taken = String(localized: "readyLines.standing.inTheCV")
    private let undo = String(localized: "readyLines.undo")
    private let putIn = String(localized: "readyLines.putIn")
    private let years = String(localized: "coach.question.years")

    @Test("A tick puts a skill in the CV, the bar counts it, and undo takes it back")
    func tickAndUndo() async throws {
        try await open(Self.oneJob, bank: "curated") { app, editor in
            #expect(!app.screen.shows(undo), "Nothing to take back")
            #expect(stands(skill, offered, on: app.screen))
            try app.screen.tap(skill)
            try await app.screen.wait("The skill is taken") { stands(skill, taken, on: app.screen) }
            #expect(editor.content.skills.map(\.name) == [skill])
            try await app.screen.waitToRead(String(localized: "readyLines.inTheCV \(1)"))
            #expect(app.shell.readyLines?.barLine.mark == nil, "No tick beside the numbers")
            try await app.screen.tap(exactly: undo)
            try await app.screen.wait("The skill goes") { stands(skill, offered, on: app.screen) }
            #expect(editor.content.skills.isEmpty)
        }
    }

    @Test("A tap on a phrase copies it and says where to paste it, until another is copied; the CV stays as it was")
    func copy() async throws {
        let profile = "Lavoro in magazzino con ordine e attenzione alla merce."
        try await open(Self.oneJob, bank: "curated") { app, editor in
            let before = editor.content
            #expect(app.screen.value(of: duty)?.isEmpty != false)
            try app.screen.tap(duty)
            try await app.screen.wait("The duty is the phrase copied") { stands(duty, copied, on: app.screen) }
            try app.screen.tap(profile)
            try await app.screen.wait("The phrase of the profile takes its place") {
                stands(profile, String(localized: "readyLines.examples.copied.profile"), on: app.screen)
            }
            #expect(app.screen.value(of: duty)?.isEmpty != false)
            #expect(app.clipboard.copied == [duty, profile] && editor.content == before)
        }
    }

    @Test("A phrase ticked in version 1.2 stands first, goes in the CV once its field is filled, and its section goes")
    func toComplete() async throws {
        let title = String(localized: "readyLines.toComplete.title")
        try await open(Self.toComplete, bank: "curated") { app, editor in
            #expect(stands(gapped, waiting, on: app.screen))
            #expect(app.screen.frame(of: gapped).maxY <= app.screen.frame(of: skill).minY)
            #expect(!app.screen.isEnabled(putIn), "Nothing is written")
            let question = app.screen.frame(of: years), button = app.screen.frame(of: putIn)
            #expect(button.maxX <= app.screen.window.frame.width && question.maxX <= button.minX)
            try app.screen.type("4", into: years)
            try await app.screen.wait("The button is ready") { app.screen.isEnabled(putIn) }
            try app.screen.tap(putIn)
            try await app.screen.wait("Nothing is left to complete") { !app.screen.shows(title) }
            #expect(editor.content.summary == "4 anni di esperienza nei magazzini." && !app.screen.shows(putIn))
        }
    }

    @Test("A tap on the circle of a phrase to complete lets it go")
    func letGo() async throws {
        try await open(Self.toComplete, bank: "curated") { app, editor in
            try app.screen.tap(gapped)
            try await app.screen.wait("The phrase goes") { !app.screen.shows(gapped) }
            #expect(editor.content.summary.isEmpty && app.shell.readyLines?.count.waiting == 0)
        }
    }

    @Test("A section shows a few phrases first, and all of them at a tap")
    func more() async throws {
        try await open(Self.oneJob, bank: "curated") { app, _ in
            let hidden = "Uso ogni giorno terminali e lettori di codici."
            #expect(!app.screen.shows(hidden))
            try app.screen.tap(String(localized: "readyLines.more \(2)"))
            try await app.screen.wait(for: hidden)
        }
    }

    @Test("Skills of public databases say where they come from and what translated them, with no phrase to copy")
    func sources() async throws {
        let card = String(localized: "readyLines.card.title.skills")
        try await open(Self.oneJob, bank: "open", card: card) { app, _ in
            let translated = String(localized: "readyLines.source.translated \("O*NET")")
            #expect(app.screen.value(of: "Leggere i modelli")?.hasPrefix(translated) == true)
            #expect(app.screen.shows(String(localized: "readyLines.intro.translated")))
            #expect(!app.screen.shows(String(localized: "readyLines.credits.own")))
            #expect(!app.screen.shows(String(localized: "readyLines.examples.footer.page")))
        }
    }

    @Test("The page of a job has example phrases under its description, and a tap copies one and opens no field")
    func examplesOnTheJobsPage() async throws {
        try await ShellInProcess.show([Self.oneJob], arguments: Self.phrases("curated"), in: .longForm) { app in
            let editor = try await app.openFirst()
            try await app.screen.wait("The phrases are read") { app.shell.readyLines?.card != nil }
            let job = try #require(editor.content.experiences.first)
            editor.openEntry(in: .experiences, id: job.id)
            try await app.screen.wait(for: duty)
            let description = String(localized: "editor.field.description")
            let delete = String(localized: "editor.entry.delete.experience")
            #expect(app.screen.frame(of: description).maxY <= app.screen.frame(of: examples).minY)
            #expect(app.screen.frame(of: duty).maxY <= app.screen.frame(of: delete).minY)
            try app.screen.tap(duty)
            try await app.screen.wait("The duty is the phrase copied") { stands(duty, copied, on: app.screen) }
            #expect(app.clipboard.copied == [duty] && !app.screen.hasTheCursor(description))
            #expect(editor.content.experiences.first?.description == "")
            try app.screen.tap(String(localized: "readyLines.more \(5)"))
            try await app.screen.wait(for: "Segnalo la merce rovinata.")
        }
    }

    @Test("A trade with no phrase written for it shows no example on the job's page")
    func noExamples() async throws {
        try await ShellInProcess.show([Self.oneJob], arguments: Self.phrases("open"), in: .longForm) { app in
            let editor = try await app.openFirst()
            try await app.screen.wait("The skills are read") { app.shell.readyLines?.card != nil }
            let job = try #require(editor.content.experiences.first)
            editor.openEntry(in: .experiences, id: job.id)
            try await app.screen.wait(for: String(localized: "editor.entry.delete.experience"))
            #expect(!app.screen.shows(examples))
        }
    }

    @Test(
        "In the form of an iPad each job has its examples, open at first only where the description is empty",
        .enabled("Only an iPad shows the fields of every job in the form") { await ListDevice.current == .pad })
    func examplesInTheForm() async throws {
        try await ShellInProcess.show([Self.twoJobs], arguments: Self.phrases("curated"), in: .padSideways) { app in
            let editor = try await app.openFirst()
            try await app.screen.wait(for: duty)
            let jobs = editor.content.experiences.map(\.id), phrases = try #require(app.shell.readyLines?.examples)
            #expect(jobs.map(phrases.areOpen) == [false, true])
            try app.screen.tap(duty)
            try await app.screen.wait("The duty is the phrase copied") { stands(duty, copied, on: app.screen) }
            #expect(app.clipboard.copied == [duty])
            try app.screen.tap(examples)
            try await app.screen.wait("The first job's open") { jobs.map(phrases.areOpen) == [true, true] }
        }
    }

    @Test("The question on the qualification the law asks for stands alone, and its answer brings the phrases")
    func qualification() async throws {
        try await open(Self.oneJob, bank: "asks") { app, _ in
            #expect(app.screen.shows(String(localized: "coach.flag.oss-qualification")))
            #expect(!app.screen.shows(duty) && !app.screen.shows(String(localized: "readyLines.intro")))
            try app.screen.tap(String(localized: "coach.no"))
            try await app.screen.wait(for: duty)
            #expect(app.screen.shows(String(localized: "readyLines.closeTrade \("Assistente familiare")")))
        }
    }

    @Test("The answer given stands at the top; Change asks again with it marked, Back changes nothing, a yes swaps")
    func changeAnswer() async throws {
        let given = String(localized: "readyLines.answer.no"), other = String(localized: "readyLines.answer.yes")
        let change = Self.change
        let yes = String(localized: "coach.yes"), no = String(localized: "coach.no")
        try await open(Self.oneJob, bank: "asks") { app, editor in
            try app.screen.tap(no)
            try await app.screen.wait("The answer stands over the phrases") {
                app.screen.shows(given) && app.screen.shows(duty)
            }
            try await app.screen.tap(exactly: change)
            try await app.screen.wait("The question is asked again, with the answer marked") {
                app.screen.isSelected(no) && !app.screen.isSelected(yes)
            }
            editor.pagesChanged(to: [.readyLines])
            try await app.screen.wait("Back leaves the answer") { app.screen.shows(given) && !app.screen.shows(yes) }
            try await app.screen.tap(exactly: change)
            try await app.screen.wait(for: yes)
            try app.screen.tap(yes)
            try await app.screen.wait("The other answer stands") { app.screen.shows(other) && !app.screen.shows(given) }
            let close = String(localized: "readyLines.closeTrade \("Assistente familiare")")
            #expect(!app.screen.shows(close), "The phrases are of the person's own trade")
        }
    }

    @Test("After a no the skill that names the qualification is said with the answer, until it goes")
    func skillToCheck() async throws {
        let given = String(localized: "readyLines.answer.no")
        let warning = String(localized: "readyLines.answer.skillToCheck \("Attestato OSS")")
        let cv = SeededCV.foreman(holding: [
            "experiences": "[\(Self.foreman)]", "skills": #"[{"name":"Attestato OSS"}]"#,
        ])
        try await open(cv, bank: "asks") { app, editor in
            try app.screen.tap(String(localized: "coach.no"))
            try await app.screen.wait("The answer is read with the skill") {
                app.screen.value(of: given) == warning
            }
            editor.content.skills.removeAll()
            try await app.screen.wait("The answer stands alone") { app.screen.value(of: given)?.isEmpty != false }
        }
    }

    @Test("After a no the warning on the answer quotes what in the CV asks for the qualification")
    func lineToCheck() async throws {
        let given = String(localized: "readyLines.answer.no"), no = String(localized: "coach.no")
        try await open(Self.oneJob, bank: "asks") { app, _ in
            try app.screen.tap(String(localized: "coach.yes"))
            try await app.screen.wait(for: skill)
            try app.screen.tap(skill)
            try await app.screen.wait("The skill is taken") { stands(skill, taken, on: app.screen) }
            try await app.screen.tap(exactly: Self.change)
            try await app.screen.wait(for: no)
            try app.screen.tap(no)
            let warning = String(localized: "readyLines.answer.toCheck \(1)")
            try await app.screen.wait("The warning has the skill under its words") {
                app.screen.value(of: given) == String(
                    localized: "readyLines.answer.toCheck.phrase \(warning) \(skill)")
            }
        }
    }

    @Test("After a no with no close trade the More menu leads to the answer, and a yes brings the phrases")
    func answerAlone() async throws {
        let title = String(localized: "readyLines.title"), more = String(localized: "editor.menu.more")
        let given = String(localized: "readyLines.answer.no")
        let card = String(localized: "readyLines.card.title.uncounted")
        try await open(Self.oneJob, bank: "alone") { app, editor in
            try app.screen.tap(String(localized: "coach.no"))
            try await app.screen.wait(for: given)
            editor.pagesChanged(to: [])
            try await app.screen.wait("The form is back, with no card") {
                !app.screen.shows(given) && !app.screen.shows(card)
            }
            try await app.screen.choose(title, in: more)
            try await app.screen.wait("The answer stands alone") {
                app.screen.shows(given) && app.screen.shows(String(localized: "readyLines.empty.title"))
            }
            #expect(!app.screen.shows(duty))
            try await app.screen.tap(exactly: Self.change)
            let yes = String(localized: "coach.yes")
            try await app.screen.wait(for: yes)
            try app.screen.tap(yes)
            try await app.screen.wait(for: duty)
        }
    }

    @Test("The X puts the card away, and nothing of it stays in the form")
    func closeCard() async throws {
        try await ShellInProcess.show([Self.oneJob], arguments: Self.phrases("curated"), in: .longForm) { app in
            _ = try await app.openFirst()
            let title = String(localized: "readyLines.card.title.uncounted")
            try await app.screen.wait(for: title)
            try await app.screen.tap(exactly: String(localized: "readyLines.card.hide.label"))
            try await app.screen.wait("The card goes") { !app.screen.shows(title) }
            #expect(app.shell.readyLines?.isInTheMenu == true)
        }
    }

    @Test("With the card put away, the More menu opens the page")
    func moreMenu() async throws {
        try await ShellInProcess.show([Self.oneJob], arguments: Self.phrases("curated"), in: .longForm) { app in
            _ = try await app.openFirst()
            try await app.screen.wait(for: String(localized: "readyLines.card.title.uncounted"))
            try await app.screen.tap(exactly: String(localized: "readyLines.card.hide.label"))
            try await app.screen.choose(
                String(localized: "readyLines.title"), in: String(localized: "editor.menu.more"))
            try await app.screen.wait(for: String(localized: "readyLines.intro"))
            #expect(app.screen.shows(duty))
        }
    }

    @Test("A CV the coach did not make has no card")
    func madeByHand() async throws {
        try await ShellInProcess.show([Self.oneJob], in: .longForm) { app in
            _ = try await app.openFirst()
            try await app.screen.wait("The offer is read") { app.shell.readyLines?.status == ReadyLinesStatus.none }
            #expect(!app.screen.shows(String(localized: "readyLines.card.title.uncounted")))
        }
    }

    @Test("The export says that a phrase waits for a value, stays on, and Review leads to the phrase")
    func exportNotice() async throws {
        try await open(Self.toComplete, bank: "curated") { app, editor in
            editor.pagesChanged(to: [])
            try await app.screen.wait("The form is back") {
                app.screen.text(in: years) == nil && app.screen.showsTheCard(of: editor)
            }
            let export = String(localized: "editor.export")
            try await app.screen.tap(exactly: export)
            try await app.screen.wait(for: String(localized: "readyLines.export.waiting \(1)"))
            let share = String(localized: "export.share")
            try await app.screen.wait("The PDF can be shared", seconds: 60) { app.screen.isEnabled(share) }
            try await app.screen.tap(exactly: String(localized: "readyLines.export.review.label"))
            try await app.screen.wait("The page opens at the phrase") {
                app.shell.exportSheet == nil && app.screen.text(in: years) == ""
            }
        }
    }

    @Test(
        "On an iPad, Review beside the page of the CV leads to the phrase that waits",
        .enabled("Only an iPad shows the page of the CV beside the form") { await ListDevice.current == .pad })
    func reviewBesideThePage() async throws {
        try await open(Self.toComplete, bank: "curated", in: .padSideways) { app, editor in
            let review = String(localized: "readyLines.export.review.label")
            editor.pagesChanged(to: [])
            try await app.screen.wait("The form is back") {
                app.screen.text(in: years) == nil && app.screen.showsTheCard(of: editor)
            }
            #expect(app.shell.exportSheet == nil, "The notice stands in the column, not in the export's sheet")
            #expect(app.screen.shows(String(localized: "readyLines.export.waiting \(1)")))
            try await app.screen.tap(exactly: review)
            try await app.screen.wait("The page opens at the phrase") { app.screen.text(in: years) == "" }
        }
    }

    @Test("At the largest text the page shows its phrases, the field and its button")
    func largestText() async throws {
        try await open(Self.toComplete, bank: "curated", in: .longFormAtTheLargestText) { app, _ in
            let field = app.screen.frame(of: years)
            let button = app.screen.frame(of: putIn)
            #expect(button.minY >= field.minY && button.maxX <= app.screen.window.frame.width)
            #expect(button.height >= TapTarget.minimumHeight)
        }
    }

    /// Whether VoiceOver reads `standing` after the phrase.
    private func stands(_ phrase: String, _ standing: String, on screen: ScreenInProcess) -> Bool {
        screen.value(of: phrase) == standing
    }

    // MARK: Opening the page

    /// What VoiceOver reads for the button that asks the question again: the question is with it.
    private static let change = [
        String(localized: "readyLines.answer.change.label"), String(localized: "coach.flag.oss-qualification"),
    ].joined(separator: ", ")

    private static func phrases(_ bank: String) -> [String] { ["-PrestoCVNextReadyLines", bank] }

    /// Opens `cv`, then the page from its card, whose title is `card`.
    private func open(
        _ cv: SeededCV, bank: String, card: String = String(localized: "readyLines.card.title.uncounted"),
        in shape: ScreenShape = .longForm, _ body: (ShellInProcess, EditorViewModel) async throws -> Void
    ) async throws {
        try await ShellInProcess.show([cv], arguments: Self.phrases(bank), in: shape) { app in
            let editor = try await app.openFirst()
            try await app.screen.wait(for: card)
            try app.screen.tap(card)
            let opened = [
                String(localized: "readyLines.intro"), String(localized: "readyLines.intro.translated"),
                String(localized: "readyLines.qualification.why"),
            ]
            try await app.screen.wait("The page opens") { opened.contains { app.screen.shows($0) } }
            try await body(app, editor)
        }
    }
}
#endif
