#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import Testing
import UIKit

/// The phrases for the person's trade on the screen (#720), from the card of the editor: invented ones, which a launch
/// argument puts in place of the bank's. Which phrases show and what a tick changes is tested on the view model; here,
/// that the screen shows it and its taps reach it.
@MainActor
@Suite("The page of the phrases for the person's trade", .keyboardToItself)
struct ReadyLinesPageTests {
    private static let foreman = #"{"role":"Foreman","company":"Venn Build","location":"","description":"","#
        + #""start":{"year":2015},"end":{"year":2019},"current":false}"#
    private static let mason = #"{"role":"Mason","company":"Oak Yard","location":"","description":"","#
        + #""start":{"year":2020},"current":true}"#
    private static let oneJob = SeededCV.foreman(holding: ["experiences": "[\(foreman)]"])
    private static let twoJobs = SeededCV.foreman(holding: ["experiences": "[\(foreman),\(mason)]"])

    private let gapped = String(localized: "readyLines.gap.number") + " anni di esperienza nei magazzini."
    private let duty = "Ricevo la merce e controllo i documenti di trasporto."
    private let skill = "Imballaggio"
    private let offered = String(localized: "readyLines.standing.offered")
    private let waiting = String(localized: "readyLines.standing.waiting")
    private let taken = String(localized: "readyLines.standing.inTheCV")
    private let undo = String(localized: "readyLines.undo")
    private let putIn = String(localized: "readyLines.putIn")
    private let years = String(localized: "coach.question.years")

    @Test("The card counts the phrases; a tick puts one in the CV, the bar counts it, and undo takes it back")
    func tickAndUndo() async throws {
        try await open(Self.oneJob, bank: "curated") { app, editor in
            #expect(!app.screen.shows(undo), "Nothing to take back")
            #expect(stands(duty, offered, on: app.screen))
            try app.screen.tap(duty)
            try await app.screen.wait("The duty is taken") {
                stands(duty, taken, on: app.screen)
            }
            #expect(editor.content.experiences.first?.description == duty)
            try app.screen.tap(skill)
            try await app.screen.wait("The skill is chosen") { app.screen.isSelected(skill) }
            #expect(editor.content.skills.map(\.name) == [skill])
            try await app.screen.waitToRead(String(localized: "readyLines.inTheCV \(2)"))
            #expect(app.shell.readyLines?.barLine.mark == nil, "No tick beside the numbers")
            try await app.screen.tap(exactly: undo)
            try await app.screen.wait("The skill goes") { !app.screen.isSelected(skill) }
            #expect(editor.content.skills.isEmpty)
        }
    }

    @Test("A phrase with a gap opens its field, and goes in the CV once the field is filled")
    func gap() async throws {
        try await open(Self.oneJob, bank: "curated") { app, editor in
            #expect(!app.screen.shows(putIn))
            try app.screen.tap(gapped)
            try await app.screen.wait("The field opens") { app.screen.text(in: years) == "" }
            #expect(stands(gapped, waiting, on: app.screen))
            #expect(!app.screen.isEnabled(putIn), "Nothing is written")
            let question = app.screen.frame(of: years), button = app.screen.frame(of: putIn)
            #expect(button.maxX <= app.screen.window.frame.width && question.maxX <= button.minX)
            #expect(editor.content.summary.isEmpty)
            try app.screen.type("4", into: years)
            try await app.screen.wait("The button is ready") { app.screen.isEnabled(putIn) }
            try app.screen.tap(putIn)
            let filled = "4 anni di esperienza nei magazzini."
            try await app.screen.wait("The phrase is in the CV") {
                stands(filled, taken, on: app.screen)
            }
            #expect(editor.content.summary == filled && !app.screen.shows(putIn))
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

    @Test("Phrases of public databases say where they come from, and that a machine translated them")
    func sources() async throws {
        try await open(Self.oneJob, bank: "open") { app, _ in
            let translated = String(localized: "readyLines.source.translated \("O*NET")")
            let line = "Cucire parti di indumenti a macchina o a mano."
            #expect(app.screen.value(of: line)?.hasPrefix(translated) == true)
            #expect(app.screen.shows(String(localized: "readyLines.intro.translated")))
            #expect(!app.screen.shows(String(localized: "readyLines.credits.own")))
        }
    }

    @Test("Which job the duties go in is asked only among more than one, and with none the page asks to add one")
    func jobs() async throws {
        let menu = String(localized: "readyLines.job")
        let add = String(localized: "readyLines.addJob")
        try await open(Self.oneJob, bank: "curated") { app, _ in
            #expect(!app.screen.shows(menu) && !app.screen.shows(add))
        }
        try await open(Self.twoJobs, bank: "curated") { app, _ in
            #expect(app.screen.shows(menu) && app.screen.reads("Venn Build"))
        }
        try await open(.foreman, bank: "curated") { app, editor in
            #expect(!app.screen.shows(menu) && !app.screen.shows(duty))
            try app.screen.tap(add)
            try await app.screen.wait("The page of the new job opens") {
                app.screen.text(in: String(localized: "editor.field.role")) == ""
            }
            #expect(editor.content.experiences.count == 1)
        }
    }

    @Test("The question on the qualification the law asks for stands alone, and its answer brings the phrases")
    func qualification() async throws {
        let card = String(localized: "readyLines.card.title.uncounted")
        try await open(Self.oneJob, bank: "asks", card: card) { app, _ in
            #expect(app.screen.shows(String(localized: "coach.flag.oss-qualification")))
            #expect(!app.screen.shows(duty) && !app.screen.shows(String(localized: "readyLines.intro")))
            try app.screen.tap(String(localized: "coach.no"))
            try await app.screen.wait(for: duty)
            #expect(app.screen.shows(String(localized: "readyLines.closeTrade \("Assistente familiare")")))
        }
    }

    @Test("The answer given stands at the top; Change asks again with it marked, Back changes nothing, a yes swaps")
    func changeAnswer() async throws {
        let card = String(localized: "readyLines.card.title.uncounted")
        let given = String(localized: "readyLines.answer.no"), other = String(localized: "readyLines.answer.yes")
        let change = Self.change
        let yes = String(localized: "coach.yes"), no = String(localized: "coach.no")
        try await open(Self.oneJob, bank: "asks", card: card) { app, editor in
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
        let card = String(localized: "readyLines.card.title.uncounted")
        let given = String(localized: "readyLines.answer.no")
        let warning = String(localized: "readyLines.answer.skillToCheck \("Attestato OSS")")
        let cv = SeededCV.foreman(holding: [
            "experiences": "[\(Self.foreman)]", "skills": #"[{"name":"Attestato OSS"}]"#,
        ])
        try await open(cv, bank: "asks", card: card) { app, editor in
            try app.screen.tap(String(localized: "coach.no"))
            try await app.screen.wait("The answer is read with the skill") {
                app.screen.value(of: given) == warning
            }
            editor.content.skills.removeAll()
            try await app.screen.wait("The answer stands alone") { app.screen.value(of: given)?.isEmpty != false }
        }
    }

    @Test("After a no with no close trade the More menu leads to the answer, and a yes brings the phrases")
    func answerAlone() async throws {
        let title = String(localized: "readyLines.title"), more = String(localized: "editor.menu.more")
        let given = String(localized: "readyLines.answer.no")
        let card = String(localized: "readyLines.card.title.uncounted")
        try await open(Self.oneJob, bank: "alone", card: card) { app, editor in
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
            let title = String(localized: "readyLines.card.title \(21)")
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
            try await app.screen.wait(for: String(localized: "readyLines.card.title \(21)"))
            try await app.screen.tap(exactly: String(localized: "readyLines.card.hide.label"))
            try await app.screen.choose(
                String(localized: "readyLines.title"), in: String(localized: "editor.menu.more"))
            try await app.screen.wait(for: String(localized: "readyLines.intro"))
            #expect(app.screen.shows(duty))
        }
    }

    @Test("A duty goes in the job picked; under the other job its row says where it is, and a tap takes it out")
    func dutyOfAnotherJob() async throws {
        let menu = String(localized: "readyLines.job")
        try await open(Self.twoJobs, bank: "curated") { app, editor in
            #expect(app.screen.shows("\(menu), Oak Yard"), "The latest job is picked first")
            try await app.screen.choose("Venn Build", in: menu)
            try await app.screen.wait("The first job is picked") {
                app.screen.shows("\(menu), Venn Build") && stands(duty, offered, on: app.screen)
            }
            try app.screen.tap(duty)
            try await app.screen.wait("The duty is taken") { stands(duty, taken, on: app.screen) }
            #expect(editor.content.experiences.map(\.description) == [duty, ""])
            try await app.screen.choose("Oak Yard", in: menu)
            let elsewhere = String(localized: "readyLines.alreadyIn \("Foreman · Venn Build")") + ", " + taken
            try await app.screen.wait("The row says which job has the duty") {
                stands(duty, elsewhere, on: app.screen)
            }
            try app.screen.tap(duty)
            try await app.screen.wait("The duty goes") { stands(duty, offered, on: app.screen) }
            #expect(editor.content.experiences.map(\.description) == ["", ""])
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
        try await open(Self.oneJob, bank: "curated") { app, editor in
            try app.screen.tap(gapped)
            try await app.screen.wait("The field opens") { app.screen.text(in: years) == "" }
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
        try await open(Self.oneJob, bank: "curated", in: .padSideways) { app, editor in
            let review = String(localized: "readyLines.export.review.label")
            #expect(!app.screen.shows(review), "Nothing waits")
            try app.screen.tap(gapped)
            try await app.screen.wait("The field opens") { app.screen.text(in: years) == "" }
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
        try await open(Self.oneJob, bank: "curated", in: .longFormAtTheLargestText) { app, _ in
            try app.screen.tap(gapped)
            try await app.screen.wait("The field opens") { app.screen.text(in: years) == "" }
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

    /// Opens `cv`, then the page from its card, whose title starts with `card`: the count of the phrases, else.
    private func open(
        _ cv: SeededCV, bank: String, card: String? = nil, in shape: ScreenShape = .longForm,
        _ body: (ShellInProcess, EditorViewModel) async throws -> Void
    ) async throws {
        try await ShellInProcess.show([cv], arguments: Self.phrases(bank), in: shape) { app in
            let editor = try await app.openFirst()
            try await app.screen.wait("The phrases are read") { app.shell.readyLines?.card != nil }
            let count = app.shell.readyLines?.count.offered ?? 0
            let title = card ?? String(localized: "readyLines.card.title \(count)")
            try await app.screen.wait(for: title)
            try app.screen.tap(title)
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
