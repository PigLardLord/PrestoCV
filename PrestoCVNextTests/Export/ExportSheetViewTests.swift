#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import Testing
import UIKit

/// The export sheet over a real PDF, made by the renderer the app ships. The renderer takes two prints at once, so
/// these tests run one after the other. They open sheets, so none runs beside a test that types.
@MainActor
@Suite(
    "Export sheet: the PDF, its look and its language are the CV's, and the share ends as it went",
    .serialized, .keyboardToItself)
struct ExportSheetViewTests {
    private let share = String(localized: "export.share")

    @Test("The sheet counts the pages of the PDF, offers it to share and in full, and closes back to the list")
    func pagesAndFullPDF() async throws {
        try await export(.foreman) { app, sheet in
            #expect(sheet.document?.pages == 1)
            #expect(app.screen.reads(String(localized: "export.pages \(1)")))
            #expect(app.screen.isEnabled(share))
            #expect(!app.screen.reads(String(localized: "export.readiness.no_email")))

            let open = String(localized: "export.preview.open \(1)")
            try await app.screen.wait(for: open)
            try app.screen.tap(open)
            let done = String(localized: "export.full.done")
            try await app.screen.wait("The full PDF opens") {
                sheet.fullPDF != nil && !app.screen.shows(open) && app.screen.shows(done)
            }
            try await app.screen.waitToRead("Dario Venn – CV.pdf")
            try app.screen.tap(done)
            try await app.screen.wait("The full PDF closes") { sheet.fullPDF == nil && app.screen.shows(open) }

            try app.screen.tap(String(localized: "export.close"))
            try await app.screen.wait("The sheet closes") { app.shell.exportSheet == nil && !app.screen.shows(share) }
        }
    }

    @Test("The look in use is chosen in each group; another colour takes its place, in the PDF's CV too")
    func lookIsChosen() async throws {
        try await export(.foreman) { app, sheet in
            let before = chosen(in: sheet)
            #expect(before.count == 3)
            for name in before { #expect(app.screen.isSelected(name), "\(name) is chosen") }
            #expect(!app.screen.reads(String(localized: "look.footer.kept")))

            let colours = try #require(sheet.lookPicker.groups.first { $0.part == .palette })
            let old = try #require(colours.items.first { $0.isSelected })
            let new = try #require(colours.items.last { !$0.isSelected })
            let firstPDF = try await madePDF(app, sheet)
            try app.screen.tap(name(of: new))
            try await app.screen.wait("The new colour is chosen") { app.screen.isSelected(name(of: new)) }
            #expect(!app.screen.isSelected(name(of: old)))
            #expect(try await madePDF(app, sheet) != firstPDF, "The PDF is made again")
            let picked = try #require(sheet.shownLook.palette)
            #expect(picked != "ocean")
            app.shell.closeExport()

            let stored = try await app.stored("Site Foreman").look
            #expect(stored?.palette == picked)
            #expect(stored?.design == "modern" && stored?.fonts == "serif")
        }
    }

    @Test("A colour from an earlier version stays chosen until another is, and then goes with its line")
    func earlierColour() async throws {
        var cv = SeededCV.foreman
        cv.look["palette"] = "sunset"
        let kept = "From an earlier version"
        let line = String(localized: "look.footer.kept")
        try await export(cv) { app, sheet in
            #expect(app.screen.isSelected(kept))
            #expect(app.screen.reads(line))
            let colours = try #require(sheet.lookPicker.groups.first { $0.part == .palette })
            let offered = try #require(colours.items.first { !$0.isSelected && name(of: $0) != designsOwn })
            try app.screen.tap(name(of: offered))
            try await app.screen.wait("The colour chosen takes its place") {
                app.screen.isSelected(name(of: offered)) && !app.screen.shows(kept)
            }
            #expect(!app.screen.reads(line))
        }
    }

    @Test("The chosen card is in sight when the sheet opens, even the last of a row wider than the screen")
    func chosenCardInSight() async throws {
        var cv = SeededCV.foreman
        cv.look["palette"] = "sunset"
        let kept = "From an earlier version"
        try await export(cv) { app, _ in
            let screen = app.screen.window.bounds
            var card = CGRect.zero
            for _ in 0..<80 {
                card = app.screen.frame(of: kept)
                if card.width > 0, card.minX >= screen.minX, card.maxX <= screen.maxX { break }
                try await Task.sleep(for: .milliseconds(25))
            }
            #expect(card.width > 0)
            #expect(card.minX >= screen.minX && card.maxX <= screen.maxX, "The chosen card lies at \(card)")
        }
    }

    @Test("In dark mode the list, the editor and the sheet are dark, each with what it holds")
    func darkMode() async throws {
        try await ShellInProcess.show([.foreman], in: ScreenShape(style: .dark)) { app in
            try await app.screen.wait(for: "Site Foreman")
            #expect(app.screen.front.traitCollection.userInterfaceStyle == .dark)
            let editor = try await app.openFirst()
            try await app.screen.openDetails(of: editor)
            #expect(app.screen.text(in: String(localized: "editor.field.title")) == "Site Foreman")
            try await app.screen.leaveDetails(of: editor)
            #expect(app.screen.front.traitCollection.userInterfaceStyle == .dark)
            try await app.screen.tap(exactly: String(localized: "editor.export"))
            try await app.screen.wait(for: share)
            let sheet = try #require(app.shell.exportSheet)
            try await waitForThePDF(app, sheet)
            #expect(app.screen.reads(String(localized: "export.pages \(1)")))
            #expect(app.screen.front.traitCollection.userInterfaceStyle == .dark)
        }
    }

    @Test("A CV that leaves colours and fonts to the design has the design's own chosen in both")
    func designsOwnLook() async throws {
        var cv = SeededCV.foreman
        cv.look = ["design": "modern"]
        try await export(cv) { app, sheet in
            let own = VoiceOverTree.elements(under: app.screen.front).filter { $0.accessibilityLabel == designsOwn }
            #expect(own.count == 2)
            #expect(own.allSatisfy { $0.accessibilityTraits.contains(.selected) })
            #expect(chosen(in: sheet).filter { $0 == designsOwn }.count == 2)
        }
    }

    @Test("At the largest text the colours are one under the other, and another can be chosen")
    func coloursAtTheLargestText() async throws {
        try await export(.foreman, in: .longFormAtTheLargestText) { app, sheet in
            let colours = try #require(sheet.lookPicker.groups.first { $0.part == .palette }).items
            let frames = colours.map { app.screen.frame(of: name(of: $0)) }
            #expect(frames.count > 2 && frames.allSatisfy { $0.height > 0 }, "\(frames)")
            for (upper, lower) in zip(frames, frames.dropFirst()) {
                #expect(lower.minX == upper.minX && lower.minY >= upper.maxY, "\(upper) then \(lower)")
            }
            let new = try #require(colours.last { !$0.isSelected })
            try app.screen.tap(name(of: new))
            try await app.screen.wait("The new colour is chosen") { app.screen.isSelected(name(of: new)) }
        }
    }

    @Test("The headings' language is named, and another one chosen is named in its place over a new PDF")
    func headingsLanguage() async throws {
        try await export(.foreman) { app, sheet in
            let change = String(localized: "export.headings.change.label")
            // The menu is read once, its name and then the language in use, not as a text and then a button
            let named = VoiceOverTree.elements(under: app.screen.front)
                .filter { $0.accessibilityLabel?.hasPrefix(change) == true }
            #expect(named.map(\.accessibilityLabel) == ["\(change), English"])
            #expect(named.allSatisfy { $0.accessibilityTraits.contains(.button) })
            #expect(app.screen.shows(String(localized: "export.headings.menu")))
            #expect(app.screen.reads(String(localized: "export.headings.notTranslated")))
            let italian = try #require(sheet.offeredLanguages.first { $0.tag == "it" })
            let firstPDF = try await madePDF(app, sheet)
            sheet.select(language: italian)
            try await app.screen.waitToRead("\(change), Italian")
            #expect(!app.screen.reads("\(change), English"))
            #expect(try await madePDF(app, sheet) != firstPDF, "The PDF is made again")
        }
    }

    @Test("At the largest text the look and the language scroll whole between the bar and Share")
    func atTheLargestText() async throws {
        try await export(.foreman, in: .phoneAtTheLargestText) { app, sheet in
            let window = app.screen.window
            let tall = window.frame
            window.frame.size.height = 844
            defer {
                window.frame = tall
                window.layoutIfNeeded()
            }
            window.setNeedsLayout()
            window.layoutIfNeeded()
            let size = app.screen.front.traitCollection.preferredContentSizeCategory
            #expect(size == .accessibilityExtraExtraExtraLarge)
            for bar in [String(localized: "export.close"), share] {
                try await app.screen.wait("\(bar) is on the screen") {
                    let frame = app.screen.frame(of: bar)
                    return !frame.isEmpty && window.bounds.contains(frame)
                }
            }

            let designs = try #require(sheet.lookPicker.groups.first { $0.part == .design })
            let chosenDesign = try #require(designs.items.first { $0.isSelected })
            let design = name(of: chosenDesign)
            try await expectInReach(design, app)
            #expect(app.screen.isSelected(design))
            let colours = try #require(sheet.lookPicker.groups.first { $0.part == .palette })
            let otherColour = try #require(colours.items.last { !$0.isSelected })
            let colour = name(of: otherColour)
            try await expectInReach(colour, app)
            let firstPDF = try await madePDF(app, sheet)
            try app.screen.tap(colour)
            try await app.screen.wait("The new colour is chosen") { app.screen.isSelected(colour) }
            let secondPDF = try await madePDF(app, sheet)
            #expect(secondPDF != firstPDF, "The PDF is made again")

            let change = String(localized: "export.headings.change.label")
            try await expectInReach(change, app)
            try await app.screen.waitToRead("\(change), English")
        }
    }

    /// The words of the sheet of an English CV on a phone in another language.
    struct Words {
        let tag: String
        let export: String
        let share: String
        let headings: String
        let language: String
        let open: String
        let done: String
    }

    @Test(
        "The sheet speaks the phone's language and names the CV's; the file's name follows the CV's",
        arguments: [
            Words(
                tag: "it", export: "Esporta PDF, Site Foreman", share: "Invia o salva il PDF",
                headings: "Lingua dei titoli", language: ", Inglese", open: "Mostra il PDF completo, 1 pagina",
                done: "Fine"),
            Words(
                tag: "de", export: "PDF exportieren, Site Foreman", share: "PDF senden oder speichern",
                headings: "Sprache der Überschriften", language: ", Englisch",
                open: "Gesamtes PDF anzeigen, 1 Seite", done: "Fertig"),
        ])
    func phoneLanguage(words: Words) async throws {
        try await ShellInProcess.show([.foreman], locale: Locale(identifier: words.tag)) { app in
            try await app.exportLatest(with: words.export)
            try await app.screen.waitToRead(words.headings)
            // The menu reads its value a moment after its name
            try await app.screen.waitToRead(words.language)
            try await app.screen.wait("The PDF is made", seconds: 60) { app.screen.isEnabled(words.share) }
            try await app.screen.tap(exactly: words.open)
            try await app.screen.wait(for: words.done)
            try await app.screen.waitToRead("Dario Venn – CV.pdf")
        }
    }

    @Test("A PDF saved or sent from the share says so and turns Close into Done; one that failed says that instead")
    func shareOutcomes() async throws {
        let failed = "The PDF could not be sent or saved. Try again."
        let saved = "PDF saved"
        let sent = "PDF sent"
        try await export(.foreman) { app, _ in
            try await shareEnding("Fail", on: app)
            try await app.screen.waitToRead(failed)
            #expect(!app.screen.reads(saved) && !app.screen.reads(sent))
            #expect(app.screen.isEnabled(share))
            #expect(app.screen.shows(String(localized: "export.close")))

            try await shareEnding("Send", on: app)
            try await app.screen.waitToRead(sent)
            #expect(!app.screen.reads(failed))
            #expect(app.screen.shows(String(localized: "export.done")))

            try await shareEnding("Save", on: app)
            try await app.screen.waitToRead(saved)
        }
    }

    @Test("A PDF that went to print says nothing, neither where it went nor that it failed, and Close stays")
    func printSaysNothing() async throws {
        try await export(.foreman) { app, _ in
            try await shareEnding("Print", on: app)
            try await app.screen.stays("Nothing is said of the print") {
                !["PDF sent", "PDF saved", "The PDF could not be sent or saved. Try again."]
                    .contains { app.screen.reads($0) }
            }
            #expect(app.screen.shows(String(localized: "export.close")))
        }
    }

    @Test("Without email and phone the PDF is made all the same, and the sheet advises to add them")
    func missingContacts() async throws {
        var cv = SeededCV.foreman
        cv.email = ""
        cv.phone = ""
        try await export(cv) { app, _ in
            #expect(app.screen.reads(String(localized: "export.pages \(1)")))
            #expect(app.screen.reads(String(localized: "export.readiness.no_email")))
            #expect(app.screen.reads(String(localized: "export.readiness.no_phone")))
            #expect(!app.screen.reads(String(localized: "export.readiness.name_required")))
            #expect(app.screen.isEnabled(share))
        }
    }

    @Test("Without a name there is no PDF to share, and the sheet says the name is needed")
    func missingName() async throws {
        var cv = SeededCV.foreman
        cv.name = ""
        try await ShellInProcess.show([cv]) { app in
            let sheet = try await openSheet(app)
            try await app.screen.waitToRead(String(localized: "export.readiness.name_required"))
            #expect(sheet.document == nil)
            #expect(!app.screen.reads(String(localized: "export.pages \(1)")))
            #expect(!app.screen.isEnabled(share))
            #expect(app.screen.value(of: share) == "No PDF to send or save. The reason is shown below.")
        }
    }

    // MARK: Helpers

    private let designsOwn = "Template default"

    /// Shows the list, opens the sheet of `cv` from its card's Export, and runs `body` once its PDF is there.
    private func export(
        _ cv: SeededCV, in shape: ScreenShape = .phone,
        _ body: (ShellInProcess, ExportSheetViewModel) async throws -> Void
    ) async throws {
        try await ShellInProcess.show([cv], arguments: ["-PrestoCVNextShareStandIn"], in: shape) { app in
            let sheet = try await openSheet(app)
            try await waitForThePDF(app, sheet)
            try await body(app, sheet)
        }
    }

    private func openSheet(_ app: ShellInProcess) async throws -> ExportSheetViewModel {
        try await app.exportLatest(with: String(localized: "list.action.export.label \("Site Foreman")"))
        try await app.screen.wait(for: share)
        return try #require(app.shell.exportSheet)
    }

    /// A print takes a few seconds on a busy machine.
    private func waitForThePDF(_ app: ShellInProcess, _ sheet: ExportSheetViewModel) async throws {
        try await app.screen.wait("The PDF is made", seconds: 60) {
            if case .done = sheet.status { app.screen.isEnabled(share) } else { false }
        }
    }

    /// The PDF on the sheet once it is made: another one takes another identity.
    private func madePDF(_ app: ShellInProcess, _ sheet: ExportSheetViewModel) async throws -> ExportID {
        try await waitForThePDF(app, sheet)
        return try #require(sheet.documentID)
    }

    /// Scrolls the sheet until `name` is on it, and expects it whole between the bar and Share.
    private func expectInReach(
        _ name: String, _ app: ShellInProcess, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let screen = app.screen
        let sheet = try #require(
            Self.scrollViews(in: screen.front).max { $0.contentSize.height < $1.contentSize.height },
            sourceLocation: sourceLocation)
        let top = screen.frame(of: String(localized: "export.close")).maxY
        let bottom = screen.frame(of: share).minY
        // Only as far as a finger can leave it
        let highest = -sheet.adjustedContentInset.top
        let lowest = max(highest, sheet.contentSize.height + sheet.adjustedContentInset.bottom - sheet.bounds.height)
        let centred = sheet.contentOffset.y + screen.frame(of: name).midY - (top + bottom) / 2
        sheet.contentOffset.y = min(lowest, max(highest, centred))
        // The frames follow the scroll a moment later
        var frame = CGRect.zero
        for _ in 0..<80 where !(frame.minY >= top && frame.maxY <= bottom && !frame.isEmpty) {
            try await Task.sleep(for: .milliseconds(25))
            frame = screen.frame(of: name)
        }
        let room = "\(name): \(frame), between \(top) and \(bottom)"
        #expect(!frame.isEmpty, "\(room)", sourceLocation: sourceLocation)
        #expect(frame.minY >= top && frame.maxY <= bottom, "\(room)", sourceLocation: sourceLocation)
        #expect(frame.minX >= 0 && frame.maxX <= screen.window.bounds.maxX, "\(room)", sourceLocation: sourceLocation)
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { scrollViews(in: $0) } + [view as? UIScrollView].compactMap { $0 }
    }

    private func shareEnding(_ way: String, on app: ShellInProcess) async throws {
        try app.screen.tap(share)
        // The whole name: "Send" also starts the sheet's own "Send or save PDF"
        try await app.screen.wait("The share offers \(way)") { app.screen.names.contains(way) }
        try app.screen.tap(way)
        try await app.screen.wait("The share goes") { !app.screen.names.contains(way) }
    }

    private func name(of item: LookPickerModel.Item) -> String {
        String(localized: LookName.of(item))
    }

    private func chosen(in sheet: ExportSheetViewModel) -> [String] {
        sheet.lookPicker.groups.flatMap(\.items).filter(\.isSelected).map { name(of: $0) }
    }
}
#endif
