#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import Testing
import UIKit

/// The export sheet over a real PDF, made by the renderer the app ships. The renderer takes two prints at once, so
/// these tests run one after the other.
@MainActor
@Suite("Export sheet: the PDF, its look and its language are the CV's, and the share ends as it went", .serialized)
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
        let kept = String(localized: "look.kept")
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

    @Test("A PDF saved from the share says so and turns Close into Done; one that failed says that instead")
    func shareOutcomes() async throws {
        try await export(.foreman) { app, _ in
            try await shareEnding("Fail", on: app)
            try await app.screen.waitToRead(String(localized: "export.share.failed"))
            #expect(app.screen.shows(String(localized: "export.close")))

            try await shareEnding("Save", on: app)
            try await app.screen.waitToRead(String(localized: "export.confirmation.saved"))
            #expect(!app.screen.reads(String(localized: "export.share.failed")))
            #expect(app.screen.shows(String(localized: "export.done")))

            try await shareEnding("Send", on: app)
            try await app.screen.waitToRead(String(localized: "export.confirmation.sent"))
        }
    }

    @Test("Without email and phone the PDF is made all the same, and the sheet advises to add them")
    func missingContacts() async throws {
        var cv = SeededCV.foreman
        cv.email = ""
        cv.phone = ""
        try await export(cv) { app, _ in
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
            _ = try await openSheet(app)
            try await app.screen.waitToRead(String(localized: "export.readiness.name_required"))
            #expect(!app.screen.isEnabled(share))
            #expect(app.screen.value(of: share) == String(localized: "export.share.unavailable"))
        }
    }

    // MARK: Helpers

    private let designsOwn = String(localized: "look.designsOwn")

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
        let button = String(localized: "list.action.export.label \("Site Foreman")")
        try await app.screen.wait(for: button)
        try app.screen.tap(button)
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
