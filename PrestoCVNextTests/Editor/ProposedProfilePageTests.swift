#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import Testing
import UIKit

/// The profile composed from the person's answers on the screen (#993), from its row in the editor: a launch argument
/// gives invented answers. What is proposed and what a tap changes is tested on the view model; here, that the screen
/// shows it, in the order VoiceOver reads it, and that its taps reach it.
@MainActor
@Suite("The page of the proposed profile", .keyboardToItself)
struct ProposedProfilePageTests {
    private static let arguments = ["-PrestoCVNextProposedProfile"]
    static let own = "Sono preciso, puntuale e mi piace lavorare in squadra."
    static let proposed = "5 anni di esperienza. Affidabilità e attenzione ai dettagli. " + own

    /// A CV in Italian whose profile is the person's answer to the coach, and whose skills are the qualities they chose.
    static func cv(summary: String = own) -> SeededCV {
        var cv = SeededCV.foreman(holding: ["skills": #"[{"name":"Affidabilità"},{"name":"Precisione"}]"#])
        cv.language = "it"
        cv.summary = summary
        return cv
    }

    private let row = String(localized: "proposedProfile.title")
    private let intro = String(localized: "proposedProfile.intro")
    private let use = String(localized: "proposedProfile.use")
    private let keep = String(localized: "corrections.keep")
    private let undo = String(localized: "corrections.undo")
    private let current = String(localized: "proposedProfile.current")

    @Test("The page reads the proposal and its ways on, the CV's text, then where each sentence comes from",
          arguments: [UIUserInterfaceStyle.light, .dark])
    func order(style: UIUserInterfaceStyle) async throws {
        var shape = ScreenShape.longForm
        shape.style = style
        try await open(in: shape) { app, _ in
            let question = String(localized: "coach.question.goals")
            let caption = String(localized: "proposedProfile.proposal")
            let quality = "Affidabilità e attenzione ai dettagli."
            // The rows alone: a form lists its headers and footers after all of its rows, so these are told by place
            let expected = [
                caption, String(localized: "corrections.edit"), Self.proposed, use, keep, Self.own,
                "5 anni di esperienza.", quality, Self.own,
            ]
            var names = app.screen.names[...]
            for name in expected {
                let place = names.firstIndex { $0.hasPrefix(name) }
                #expect(place != nil, "\(name) comes in its turn: \(app.screen.names)")
                if let place { names = names[(place + 1)...] }
            }
            let down = [intro, caption, use, current, Self.own, String(localized: "proposedProfile.sources"), quality]
            let tops = down.map { app.screen.frame(of: $0).minY }
            #expect(tops == tops.sorted() && Set(tops).count == down.count, "\(down) stand in this order: \(tops)")
            #expect(app.screen.names.contains {
                $0.hasPrefix(Self.own) && $0.contains(String(localized: "proposedProfile.source.answer \(question)"))
            })
        }
    }

    @Test("Use this profile changes the CV, and Undo gives the text back")
    func useAndUndo() async throws {
        try await open { app, editor in
            try await app.screen.tap(exactly: use)
            try await app.screen.wait("The CV has the profile") { editor.content.summary == Self.proposed }
            try await app.screen.waitToRead(String(localized: "proposedProfile.decided.used"))
            #expect(!app.screen.shows(intro))
            try await app.screen.tap(exactly: undo)
            try await app.screen.wait("The text is back") { editor.content.summary == Self.own }
            try await app.screen.wait(for: use)
        }
    }

    @Test("Keep my text changes nothing; the row says so, and on a later visit Review opens the card again")
    func keepAndReview() async throws {
        try await open { app, editor in
            try await app.screen.tap(exactly: keep)
            let kept = String(localized: "corrections.decided.kept")
            try await app.screen.waitToRead(kept)
            editor.pagesChanged(to: [])
            try await app.screen.wait("The form is back, and its row says the decision") {
                // While the page slides away, the row under it takes no tap
                app.screen.showsTheCard(of: editor) && !app.screen.shows(undo)
                    && app.screen.names.contains { $0.hasPrefix(row) && $0.contains(kept) }
            }
            try app.screen.tap(row)
            let review = String(localized: "readyLines.export.review")
            try await app.screen.wait("The page is back") {
                app.screen.shows(review) && !app.screen.showsTheCard(of: editor)
            }
            try await app.screen.tap(exactly: review)
            try await app.screen.wait(for: use)
            #expect(editor.content.summary == Self.own)
        }
    }

    @Test("After a decision the page shows the whole text of the profile, not its first line alone")
    func decidedText() async throws {
        try await open { app, _ in
            let used = String(localized: "proposedProfile.decided.used")
            try await app.screen.tap(exactly: use)
            try await app.screen.waitToRead(used)
            let words = app.screen.frame(of: used)
            let traits = app.screen.window.traitCollection
            let font = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traits)
            let needed = Self.proposed.boundingRect(
                with: CGSize(width: words.width + 1, height: .greatestFiniteMagnitude),
                options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil).height
            // The text on one line leaves the row about three lines tall
            #expect(needed > font.lineHeight * 2.5)
            #expect(words.height > needed + font.lineHeight, "The text needs \(needed) points: \(words)")
        }
    }

    @Test("A profile used before the CV was opened again: Review shows both texts, and Keep my text goes back")
    func reviewUsed() async throws {
        try await open { app, editor in
            let review = String(localized: "readyLines.export.review")
            try await app.screen.tap(exactly: use)
            try await app.screen.wait("The CV has the profile") { editor.content.summary == Self.proposed }
            await editor.saveNow()
            editor.pagesChanged(to: [])
            #expect(app.shell.deselect() == .left)
            try await app.screen.wait("The CV is closed") { app.shell.editor == nil }
            let again = try await app.openFirst()
            try await openPage(of: again, in: app, showing: review)
            #expect(!app.screen.shows(undo) && !app.screen.shows(intro))
            try await app.screen.tap(exactly: review)
            try await app.screen.wait(for: use)
            let theirs = String(localized: "corrections.written")
            #expect(app.screen.shows(Self.proposed) && app.screen.shows(theirs) && app.screen.shows(Self.own))
            #expect(!app.screen.shows(String(localized: "corrections.edit")) && !app.screen.shows(current))
            try await app.screen.tap(exactly: keep)
            try await app.screen.wait("The text is back") { again.content.summary == Self.own }
            try await app.screen.waitToRead(String(localized: "corrections.decided.kept"))
            #expect(app.screen.shows(undo))
        }
    }

    @Test("A sentence that seems cut off is said to be left out, under the CV's text; more are counted")
    func leftOut() async throws {
        let one = String(localized: "proposedProfile.leftOut"), cutOff = "Mi piace lavorare con"
        try await open(Self.cv(summary: "Sono puntuale.\n" + cutOff)) { app, _ in
            #expect(app.screen.shows(one))
            #expect(app.screen.frame(of: current).maxY <= app.screen.frame(of: one).minY)
        }
        // A blank line ends a sentence, or the two would be read as one
        try await open(Self.cv(summary: cutOff + "\n\n" + "Lavoro bene con")) { app, _ in
            #expect(!app.screen.shows(one))
            #expect(app.screen.shows(String(localized: "proposedProfile.leftOut.several \(2)")))
        }
        try await open { app, _ in #expect(!app.screen.shows(one)) }
    }

    @Test("The buttons are as wide as each other: one under the other where a title takes two lines beside the other")
    func buttons() async throws {
        // Half of this width is too little for one line of the longer title, and enough for each of its words
        var narrow = ScreenShape.longForm
        narrow.width = 300
        try await open(in: narrow) { app, _ in
            let use = app.screen.frame(of: use), keep = app.screen.frame(of: keep)
            #expect(use.maxY <= keep.minY && use.width == keep.width && use.height == keep.height, "\(use) \(keep)")
        }
        var wide = ScreenShape.longForm
        wide.width = 700
        try await open(in: wide) { app, _ in
            let use = app.screen.frame(of: use), keep = app.screen.frame(of: keep)
            #expect(use.maxX <= keep.minX && use.minY == keep.minY, "\(use) \(keep)")
            #expect(abs(use.width - keep.width) < 0.5 && use.height == keep.height, "\(use) \(keep)")
        }
    }

    @Test("Edit opens the proposal in a field: its words go in the CV, and with none the button is off")
    func edit() async throws {
        try await open { app, editor in
            try await app.screen.tap(exactly: String(localized: "corrections.edit"))
            let field = String(localized: "proposedProfile.proposal")
            try await app.screen.wait("The field opens on the proposal") {
                app.screen.hasTheCursor(field) && app.screen.text(in: field) == Self.proposed
            }
            #expect(!app.screen.shows(String(localized: "editor.section.summary")), "The label alone")
            let useEdited = String(localized: "corrections.useEdited")
            try app.screen.type(" ", into: field)
            try await app.screen.wait("The button is off") { !app.screen.isEnabled(useEdited) }
            try app.screen.type("Sono puntuale.", into: field)
            try await app.screen.wait("The words are typed") { app.screen.isEnabled(useEdited) }
            try await app.screen.tap(exactly: useEdited)
            try await app.screen.wait("The CV has the words") { editor.content.summary == "Sono puntuale." }
            try await app.screen.waitToRead(String(localized: "corrections.decided.edited"))
        }
    }

    @Test("With no profile in the CV the page has no text to compare, and Not now in place of Keep my text")
    func noText() async throws {
        try await open(Self.cv(summary: "")) { app, _ in
            #expect(app.screen.shows(String(localized: "proposedProfile.notNow")))
            #expect(!app.screen.shows(keep) && !app.screen.shows(current))
        }
    }

    @Test("A CV with no answers beside it has no row")
    func noRow() async throws {
        try await ShellInProcess.show([Self.cv()], in: .longForm) { app in
            _ = try await app.openFirst()
            let profile = try #require(app.shell.proposedProfile)
            await profile.load()
            #expect(profile.rowLine == nil && !app.screen.shows(row))
        }
    }

    @Test("At the largest text the buttons stand one under the other, inside the screen, each a full tap target")
    func largestText() async throws {
        try await open(in: .longFormAtTheLargestText) { app, _ in
            let use = app.screen.frame(of: use), keep = app.screen.frame(of: keep)
            #expect(use.maxY <= keep.minY && min(use.height, keep.height) >= TapTarget.minimumHeight)
            #expect(max(use.maxX, keep.maxX) <= app.screen.window.frame.width)
        }
    }

    /// Opens the CV, then the page from its row.
    private func open(
        _ cv: SeededCV = cv(), in shape: ScreenShape = .longForm,
        _ body: (ShellInProcess, EditorViewModel) async throws -> Void
    ) async throws {
        try await ShellInProcess.show([cv], arguments: Self.arguments, in: shape) { app in
            let editor = try await app.openFirst()
            try await openPage(of: editor, in: app, showing: intro)
            try await body(app, editor)
        }
    }

    /// Opens the page from its row in the form of `editor`, until it shows `words`.
    private func openPage(of editor: EditorViewModel, in app: ShellInProcess, showing words: String) async throws {
        try await app.screen.wait(for: row)
        try app.screen.tap(row)
        // Until the page has slid in, the form under it is in the window too
        try await app.screen.wait("The page covers the form") {
            app.screen.shows(words) && !app.screen.showsTheCard(of: editor)
        }
    }
}
#endif
