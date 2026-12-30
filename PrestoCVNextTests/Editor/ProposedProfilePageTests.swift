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

    @Test("Edit opens the proposal in a field: its words go in the CV, and with none the button is off")
    func edit() async throws {
        try await open { app, editor in
            try await app.screen.tap(exactly: String(localized: "corrections.edit"))
            let field = String(localized: "proposedProfile.proposal")
            try await app.screen.wait("The field opens on the proposal") {
                app.screen.hasTheCursor(field) && app.screen.text(in: field) == Self.proposed
            }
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
            try await app.screen.wait(for: row)
            try app.screen.tap(row)
            // Until the page has slid in, the form under it is in the window too
            try await app.screen.wait("The page covers the form") {
                app.screen.shows(intro) && !app.screen.showsTheCard(of: editor)
            }
            try await body(app, editor)
        }
    }
}
#endif
