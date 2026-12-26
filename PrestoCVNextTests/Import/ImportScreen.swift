#if os(iOS)
@testable import PrestoCV
import PrestoCVComposition
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit

/// The import's screen as the app makes it, for the tests of the screen and of the sheets it opens: Mail, the share
/// sheet, the camera and the file picker are the app's stand-ins, as the launch arguments of the UI tests ask for.
@MainActor
struct ImportScreen {
    let screen: ScreenInProcess
    let importer: ImportViewModel

    /// Opens the import over an empty store, with the launch arguments of `fixtures`, while `body` runs.
    static func open(
        _ fixtures: [String], in shape: ScreenShape = .phone, _ body: (ImportScreen) async throws -> Void
    ) async throws {
        let composition = try await ScreenInProcess.composition(["-PrestoCVNextEmptyStorage"] + fixtures)
        let importer = composition.screens.makeImport(support: {
            composition.settings.makeSupport { version, build in "Help with \(version) (\(build))" }
        })
        let view = NavigationStack { ImportView(importer: importer) }
            .environment(\.sharesWithStandIn, composition.sharesWithStandIn)
            .environment(\.mailsWithStandIn, composition.mailsWithStandIn)
            .environment(\.cameraStandIn, composition.scanFixture?.pages)
            .environment(\.archivePickerStandIn, composition.archiveFixture?.file)
        try await ScreenInProcess.show(view, in: shape) { screen in
            try await screen.wait(for: String(localized: "import.pdf.button"))
            try await body(ImportScreen(screen: screen, importer: importer))
        }
    }

    /// Opens the camera's stand-in, as the scan among the ways to start does, and chooses `button` in it.
    func scan(thenTap button: String) async throws {
        importer.scan()
        try await screen.wait(for: "Save")
        try screen.tap(button)
    }

    /// Waits for the alert of `problem`, with its title and what it says to do.
    func waitForAlert(of problem: ImportProblem, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let title = String(localized: ImportProblemAlert.title(of: problem))
        // The text recognition of a scan or a PDF may take seconds
        try await screen.wait("\(title) shows", seconds: 30, sourceLocation: sourceLocation) { screen.shows(title) }
        let message = String(localized: ImportProblemAlert.message(of: problem))
        #expect(screen.shows(message), "It says \(message); it reads \(screen.names)", sourceLocation: sourceLocation)
        #expect(importer.status == .failed(problem), sourceLocation: sourceLocation)
    }

    /// Checks that the sheet over the import has the largest text size, so that what it shows is measured at that size.
    func expectTheSheetAtTheLargestText(sourceLocation: SourceLocation = #_sourceLocation) {
        let sheet = screen.window.rootViewController?.presentedViewController
        #expect(sheet?.traitCollection.preferredContentSizeCategory == .accessibilityExtraExtraExtraLarge,
                "The sheet has the largest text size", sourceLocation: sourceLocation)
    }

    /// Checks that `name` shows whole at the largest text size: as tall as all its words need at the width it has. A
    /// row's frame is cut at the row's own edge, so words that run past it, or are cut short, show only in the height.
    /// `drawn` gives the words on the screen where VoiceOver reads more than they say, such as the number of a step.
    func expectWhole(
        _ name: String, drawn: String? = nil, style: UIFont.TextStyle = .body,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        expectWithinTheWidth(name, sourceLocation: sourceLocation)
        let largest = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        let font = UIFont.preferredFont(forTextStyle: style, compatibleWith: largest)
        let frame = screen.frame(of: name)
        let room = CGSize(width: frame.width + 1, height: .greatestFiniteMagnitude)
        let needed = (drawn ?? name).boundingRect(
            with: room, options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil
        ).height
        #expect(frame.height > needed - font.lineHeight / 2, "\(name) needs \(needed) points: \(frame)",
                sourceLocation: sourceLocation)
    }

    /// Checks that the sheet over the import scrolls when it is as tall as a phone, too short for its content.
    func expectTheSheetToScroll(sourceLocation: SourceLocation = #_sourceLocation) throws {
        try withTheFormOfAPhone(sourceLocation: sourceLocation) { form in
            let scrolls = form.map { $0.isScrollEnabled && $0.contentSize.height > $0.bounds.height }
            #expect(scrolls == true, "The sheet scrolls: \(String(describing: form))", sourceLocation: sourceLocation)
        }
    }

    /// Checks that on a phone the last line of the sheet over the import, `last`, scrolls clear of the button pinned at
    /// the sheet's bottom.
    func expectTheEndOfTheSheet(
        _ last: String, clearOf button: String, sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        try withTheFormOfAPhone(sourceLocation: sourceLocation) { form in
            let form = try #require(form, sourceLocation: sourceLocation)
            let start = form.contentOffset
            defer { form.contentOffset = start }
            form.contentOffset.y = form.contentSize.height + form.adjustedContentInset.bottom - form.bounds.height
            form.layoutIfNeeded()
            let line = screen.frame(of: last)
            let pinned = screen.frame(of: button)
            #expect(!line.isEmpty && line.maxY <= pinned.minY + 0.5, "\(last) at \(line), the button at \(pinned)",
                    sourceLocation: sourceLocation)
            #expect(pinned.maxY <= screen.window.bounds.maxY + 0.5, "The button stays in view: \(pinned)",
                    sourceLocation: sourceLocation)
        }
    }

    /// Gives `body` the scroll view of the sheet over the import, while the window is as tall as a phone.
    private func withTheFormOfAPhone(
        sourceLocation: SourceLocation, _ body: (UIScrollView?) throws -> Void
    ) throws {
        let window = screen.window
        let whole = window.frame
        window.frame.size.height = 844
        defer {
            window.frame = whole
            window.layoutIfNeeded()
        }
        window.setNeedsLayout()
        window.layoutIfNeeded()
        let presented = window.rootViewController?.presentedViewController
        let sheet = try #require(presented?.view, sourceLocation: sourceLocation)
        let form = Self.scrollViews(in: sheet).max { $0.contentSize.height < $1.contentSize.height }
        try body(form)
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { scrollViews(in: $0) } + [view as? UIScrollView].compactMap { $0 }
    }

    /// Checks that `name` shows and stays within the screen's width.
    func expectWithinTheWidth(_ name: String, sourceLocation: SourceLocation = #_sourceLocation) {
        let frame = screen.frame(of: name)
        #expect(!frame.isEmpty, "\(name) shows; it reads \(screen.names)", sourceLocation: sourceLocation)
        #expect(frame.minX >= -0.5 && frame.maxX <= screen.window.bounds.maxX + 0.5,
                "\(name) stays within the width: \(frame)", sourceLocation: sourceLocation)
    }

    /// A PDF of one page with a drawing and no text.
    static func pdfWithoutText() -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            UIColor.gray.setFill()
            context.fill(page.insetBy(dx: 200, dy: 300))
        }
    }
}
#endif
