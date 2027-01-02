#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import Testing
import UIKit

/// The corrections of the person's own texts on the screen (#993), from the card of the editor: invented ones, which a
/// launch argument puts in place of the on-device model's. What is proposed and what a tap changes is tested on the
/// view model; here, that the screen shows it and its taps reach it.
@MainActor
@Suite("The page of the corrections of the person's own texts", .keyboardToItself)
struct CorrectionsPageTests {
    private static let arguments = ["-PrestoCVNextCorrections"]
    static let written = "preparo gli ordini con il lettore di codici perche sono precisa"
    static let corrected = "Preparo gli ordini con il lettore di codici perché sono precisa."
    static let cutOff = "Mi piace lavorare con"
    private static let storeman = #"[{"role":"Magazziniera","company":"Venn Logistica","location":"","description":""#
        + written + #"","start":{"year":2015},"end":{"year":2019},"current":false}]"#

    /// A CV in Italian with a text to correct and a sentence cut off.
    static var cv: SeededCV {
        var cv = SeededCV.foreman(holding: ["experiences": storeman])
        cv.language = "it"
        cv.summary = cutOff
        return cv
    }

    /// The same with the text to correct in a job at each of `companies`.
    private static func cv(at companies: [String]) -> SeededCV {
        let jobs = companies.map { storeman.dropFirst().dropLast().replacing("Venn Logistica", with: $0) }
        var cv = cv
        cv.sections["experiences"] = "[" + jobs.joined(separator: ",") + "]"
        return cv
    }

    private let intro = String(localized: "corrections.intro")
    private let card = String(localized: "corrections.card.title \(1)")
    private var job: String { String(localized: "editor.section.experience") + " · Venn Logistica" }
    private var summary: String { String(localized: "editor.section.summary") }

    @Test("The card opens the page; Use the correction changes the CV, and Undo gives the text back")
    func useAndUndo() async throws {
        try await open { app, editor in
            #expect(app.screen.shows(String(localized: "corrections.cutOff.title")))
            #expect(app.screen.shows(Self.written), "The person's own text stands first")
            try await app.screen.tap(exactly: button("corrections.use", job))
            try await app.screen.wait("The CV has the correction") {
                editor.content.experiences.first?.description == Self.corrected
            }
            try await app.screen.waitToRead(String(localized: "corrections.decided.used"))
            try await app.screen.tap(exactly: button("corrections.undo", job))
            try await app.screen.wait("The text is back") {
                editor.content.experiences.first?.description == Self.written
            }
            try await app.screen.wait(for: button("corrections.use", job))
        }
    }

    @Test("A sentence cut off is left as it is, or completed in its field, whose button is off with no words")
    func complete() async throws {
        try await open { app, editor in
            try await app.screen.tap(exactly: button("corrections.complete", summary))
            let field = String(localized: "corrections.written")
            try await app.screen.wait("The field opens on the person's words") {
                app.screen.hasTheCursor(field) && app.screen.text(in: field) == Self.cutOff
            }
            let use = button("corrections.useEdited", summary)
            try app.screen.type(Self.cutOff + " i colleghi.", into: field)
            try await app.screen.wait("The words are typed") { app.screen.isEnabled(use) }
            try await app.screen.tap(exactly: use)
            try await app.screen.wait("The CV has the whole sentence") {
                editor.content.summary == Self.cutOff + " i colleghi."
            }
            try await app.screen.waitToRead(String(localized: "corrections.decided.completed"))
        }
    }

    @Test("Edit opens the corrected text in a field, and Cancel leaves everything as it was")
    func edit() async throws {
        try await open { app, editor in
            try await app.screen.tap(exactly: button("corrections.edit", job))
            let field = String(localized: "corrections.proposed")
            try await app.screen.wait("The field opens on the correction") {
                app.screen.text(in: field) == Self.corrected
            }
            try await app.screen.tap(exactly: button("editor.cancel", job))
            try await app.screen.wait(for: button("corrections.use", job))
            #expect(editor.content.experiences.first?.description == Self.written)
        }
    }

    @Test("Words typed for a text changed since are on the page when it opens again, to copy: the card says why first")
    func fieldKept() async throws {
        try await open { app, editor in
            try await app.screen.tap(exactly: button("corrections.edit", job))
            let field = String(localized: "corrections.proposed"), words = "Preparo ordini."
            try await app.screen.wait("The field opens on the correction") {
                app.screen.hasTheCursor(field) && app.screen.text(in: field) == Self.corrected
            }
            try app.screen.type(words, into: field)
            try await app.screen.wait("The words are typed") { app.shell.corrections?.editing?.words == words }
            editor.pagesChanged(to: [])
            try await app.screen.wait("The form is back") { app.screen.showsTheCard(of: editor) }
            editor.content.experiences[0].description = "Preparo pacchi."
            app.shell.corrections?.open()
            try await app.screen.wait("The page shows the field with the words, and the text they were typed for") {
                app.screen.shows(intro) && app.screen.text(in: field) == words && app.screen.shows(Self.written)
            }
            let line = String(localized: "corrections.field.textGone"), cancel = button("editor.cancel", job)
            // All in waits: an `#expect` of a text after waits compares with the words of one of them (Swift 6.4)
            try await app.screen.wait("VoiceOver reads why, then the words, then the one way on, under each other") {
                app.screen.names.filter { [line, field, cancel].contains($0) } == [line, field, cancel]
                    && app.screen.frame(of: line).maxY <= app.screen.frame(of: field).minY
                    && !app.screen.shows(button("corrections.useEdited", job))
            }
            try await app.screen.stays("The keyboard stays down") { !app.screen.hasTheCursor(field) }
            try await app.screen.wait("The words can be selected, and copied from there") { app.screen.selects(field) }
            try await app.screen.tap(exactly: button("corrections.complete", summary))
            try await app.screen.wait("The words stay when another field is asked for, and the new text too") {
                app.screen.text(in: field) == words && !app.screen.shows(button("corrections.useEdited", summary))
                    && editor.content.experiences[0].description == "Preparo pacchi."
            }
            try await app.screen.tap(exactly: cancel)
            try await app.screen.wait("Cancel ends it") {
                !app.screen.shows(line) && app.shell.corrections?.editing == nil
            }
        }
    }

    @Test("With words typed in a field out of sight, a tap to open another one brings it back, with the words")
    func anotherField() async throws {
        // Jobs enough for the last one's card to be more than a screen under the sentence cut off, which comes first
        let companies = ["Venn Logistica", "Prova Trasporti", "Esempio Depositi", "Campione Magazzini"]
        let last = String(localized: "editor.section.experience") + " · " + companies[3]
        try await ShellInProcess.show(
            [Self.cv(at: companies)], arguments: Self.arguments, in: ScreenShape(height: 700)
        ) { app in
            _ = try await app.openFirst()
            let corrections = try #require(app.shell.corrections)
            try await app.screen.wait("The texts are read") { corrections.status == .toDecide(5) }
            corrections.open()
            try await app.screen.tap(exactly: button("corrections.complete", summary))
            let field = String(localized: "corrections.written"), words = Self.cutOff + " i colleghi."
            try await app.screen.wait("The field opens") { app.screen.hasTheCursor(field) }
            try app.screen.type(words, into: field)
            try await app.screen.wait("The words are typed") { corrections.editing?.words == words }
            let edit = button("corrections.edit", last)
            try await app.screen.wait("Edit of the other card is reached, with the field out of sight") {
                app.screen.scrollToTheEnd()
                return app.screen.shows(edit) && !app.screen.isInSight(field)
            }
            try await app.screen.tap(exactly: edit)
            try await app.screen.wait("The field is on the screen, with the cursor and the words") {
                app.screen.hasTheCursor(field) && app.screen.text(in: field) == words && app.screen.isInSight(field)
            }
            #expect(corrections.editing?.isCompleting == true, "The other field did not open")
        }
    }

    @Test("Cards that leave the page together with a tap to open another field do not take the open one out of sight")
    func cardsLeaveWithTheTap() async throws {
        let companies = ["Venn Logistica", "Prova Trasporti", "Esempio Depositi", "Campione Magazzini"]
        let last = String(localized: "editor.section.experience") + " · " + companies[3]
        try await ShellInProcess.show([Self.cv(at: companies)], arguments: Self.arguments, in: .longForm) { app in
            let editor = try await app.openFirst()
            let corrections = try #require(app.shell.corrections)
            try await app.screen.wait("The texts are read") { corrections.status == .toDecide(5) }
            corrections.open()
            try await app.screen.tap(exactly: button("corrections.edit", last))
            let field = String(localized: "corrections.proposed"), words = "Preparo ordini."
            try await app.screen.wait("The field opens") { app.screen.hasTheCursor(field) }
            try app.screen.type(words, into: field)
            try await app.screen.wait("The words are typed") { corrections.editing?.words == words }
            try await app.screen.tap(exactly: button("corrections.edit", job))
            // Before the screen is drawn again: the open card was the fifth and is now the second
            for index in 0..<3 { editor.content.experiences[index].description = "" }
            try await app.screen.wait("The field is on the screen, with the cursor and the words") {
                corrections.items.count == 2 && app.screen.hasTheCursor(field)
                    && app.screen.text(in: field) == words && app.screen.isInSight(field)
            }
        }
    }

    @Test("What was decided on an earlier visit stands under its own header, with Review, and the menu leads there")
    func decidedBefore() async throws {
        try await open { app, editor in
            let header = String(localized: "corrections.decided.header")
            try await app.screen.tap(exactly: button("corrections.keep", job))
            try await app.screen.waitToRead(String(localized: "corrections.decided.kept"))
            try await app.screen.tap(exactly: button("corrections.leave", summary))
            try await app.screen.wait("Nothing is left") { app.shell.corrections?.status == .allDecided }
            editor.pagesChanged(to: [])
            try await app.screen.wait("The form is back, with no card") {
                app.screen.showsTheCard(of: editor) && !app.screen.shows(card) && !app.screen.shows(intro)
            }
            try await app.screen.choose(
                String(localized: "corrections.title"), in: String(localized: "editor.menu.more"))
            try await app.screen.waitToRead(String(localized: "corrections.allDecided.title"))
            #expect(app.screen.shows(header))
            try await app.screen.tap(exactly: button("readyLines.export.review", job))
            try await app.screen.wait(for: button("corrections.use", job))
            #expect(editor.content.experiences.first?.description == Self.written, "Review changes nothing")
        }
    }

    @Test("The X puts the card away")
    func closeCard() async throws {
        try await ShellInProcess.show([Self.cv], arguments: Self.arguments, in: .longForm) { app in
            _ = try await app.openFirst()
            try await app.screen.wait(for: card)
            try await app.screen.tap(exactly: String(localized: "corrections.card.hide.label"))
            try await app.screen.wait("The card goes") { !app.screen.shows(card) }
        }
    }

    @Test("The export's one card has the phrases that wait, then the corrections, whose Review opens their page")
    func exportNotice() async throws {
        let arguments = Self.arguments + ["-PrestoCVNextReadyLines", "curated"]
        try await ShellInProcess.show([Self.cv], arguments: arguments, in: .longForm) { app in
            let editor = try await app.openFirst()
            try await app.screen.wait(for: card)
            let phrases = try #require(app.shell.readyLines)
            try await app.screen.wait("The phrases are read") { phrases.card != nil }
            let gapped = String(localized: "readyLines.gap.number") + " anni di esperienza nei magazzini."
            phrases.open()
            try await app.screen.wait(for: gapped)
            try app.screen.tap(gapped)
            try await app.screen.wait("The phrase waits") { phrases.count.waiting == 1 }
            editor.pagesChanged(to: [])
            try await app.screen.wait("The form is back") { app.screen.showsTheCard(of: editor) }
            app.shell.openExport()
            let waiting = String(localized: "readyLines.export.waiting \(1)")
            try await app.screen.wait("Both rows show") { app.screen.shows(waiting) && app.screen.shows(card) }
            #expect(app.screen.frame(of: waiting).maxY <= app.screen.frame(of: card).minY)
            try await app.screen.tap(exactly: String(localized: "corrections.export.review.label"))
            try await app.screen.wait("The page opens") { app.shell.exportSheet == nil && app.screen.shows(intro) }
        }
    }

    @Test("With nothing to correct the editor shows no card")
    func nothing() async throws {
        try await ShellInProcess.show([.foreman], arguments: Self.arguments, in: .longForm) { app in
            _ = try await app.openFirst()
            try await app.screen.wait("The texts are read") { app.shell.corrections?.status == .nothing }
            #expect(!app.screen.shows(card) && app.shell.corrections?.isInTheMenu == false)
        }
    }

    @Test("An App Store install has the card, the way in the menu, the row over the export and the page")
    func inTheAppStore() async throws {
        let arguments = Self.arguments + ["-PrestoCVNextDistribution", "production"]
        try await ShellInProcess.show([Self.cv], arguments: arguments, in: .longForm) { app in
            _ = try await app.openFirst()
            try await app.screen.wait(for: card)
            #expect(app.shell.corrections?.isInTheMenu == true)
            app.shell.openExport()
            let review = String(localized: "corrections.export.review.label")
            try await app.screen.wait("The row is over the export") {
                app.shell.exportSheet != nil && app.screen.shows(card) && app.screen.shows(review)
            }
            try await app.screen.tap(exactly: review)
            try await app.screen.wait("The page opens") { app.shell.exportSheet == nil && app.screen.shows(intro) }
        }
    }

    @Test("A CV started blank, which keeps no language, has the corrections of the one its words are in")
    func languageOfTheWords() async throws {
        var cv = Self.cv
        cv.language = nil
        cv.summary = "Lavoro in magazzino da dieci anni e mi piace organizzare bene gli ordini della giornata."
        try await ShellInProcess.show([cv], arguments: Self.arguments, in: .longForm) { app in
            _ = try await app.openFirst()
            try await app.screen.wait(for: card)
        }
    }

    @Test("Over a sentence cut off alone the page says nothing of corrections, nor of who proposes them")
    func cutOffAlone() async throws {
        let source = String(localized: "corrections.ai")
        try await open { app, _ in #expect(app.screen.shows(source), "With a correction it does") }
        var cv = SeededCV.foreman(holding: [:])
        cv.language = "it"
        cv.summary = Self.cutOff
        try await ShellInProcess.show([cv], arguments: Self.arguments, in: .longForm) { app in
            _ = try await app.openFirst()
            let card = String(localized: "corrections.card.cutOff \(1)")
            try await app.screen.wait(for: card)
            try app.screen.tap(card)
            try await app.screen.wait(for: button("corrections.complete", summary))
            #expect(!app.screen.shows(intro) && !app.screen.shows(source))
        }
    }

    @Test("At the largest text the buttons stand one under the other, inside the screen, each a full tap target")
    func largestText() async throws {
        try await open(in: .longFormAtTheLargestText) { app, _ in
            let use = app.screen.frame(of: button("corrections.use", job))
            let keep = app.screen.frame(of: button("corrections.keep", job))
            #expect(use.maxY <= keep.minY && use.height >= TapTarget.minimumHeight)
            #expect(use.maxX <= app.screen.window.frame.width && keep.maxX <= app.screen.window.frame.width)
        }
    }

    /// What VoiceOver reads for a button of the card of the text at `place`.
    private func button(_ title: String.LocalizationValue, _ place: String) -> String {
        String(localized: "corrections.action \(String(localized: title)) \(place)")
    }

    /// Opens the CV, then the page from its card.
    private func open(
        in shape: ScreenShape = .longForm, _ body: (ShellInProcess, EditorViewModel) async throws -> Void
    ) async throws {
        try await ShellInProcess.show([Self.cv], arguments: Self.arguments, in: shape) { app in
            let editor = try await app.openFirst()
            try await app.screen.wait(for: card)
            try app.screen.tap(card)
            // Until the page has slid in, the form under it is in the window too, with a field of the same words
            try await app.screen.wait("The page covers the form") {
                app.screen.shows(intro) && !app.screen.showsTheCard(of: editor)
            }
            try await body(app, editor)
        }
    }
}
#endif
