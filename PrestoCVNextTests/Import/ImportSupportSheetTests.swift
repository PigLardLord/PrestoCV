#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing

/// The sheet Contact Support opens from the import's alert: which CV it offers to attach, and what the mail or the
/// share then holds. Mail and the share sheet are the app's stand-ins; the system's own stay with the UI tests.
@MainActor
@Suite("Contact Support, from an import that failed, sends the CV only when the person says so", .keyboardToItself)
struct ImportSupportSheetTests {
    private let line = String(localized: "import.support.line")
    private let attachPDF = String(localized: "import.support.attach.pdf")
    private let attachScan = String(localized: "import.support.attach.scan")
    private let write = String(localized: "import.support.write")
    private let cancel = String(localized: "import.support.cancel")
    private let choosePDF = String(localized: "import.pdf.button")

    private func contactSupport(_ page: ImportScreen, after problem: ImportProblem) async throws {
        try await page.waitForAlert(of: problem)
        try page.screen.tap(String(localized: "import.error.contactSupport"))
        try await page.screen.wait(for: line)
    }

    /// The sheet after a PDF with no text, with the launch argument of Mail's answer.
    private func afterAPDF(
        mail: String, in shape: ScreenShape = .phone, _ body: (ImportScreen) async throws -> Void
    ) async throws {
        let fixtures = ["-PrestoCVNextMail", mail, "-PrestoCVNextShareStandIn"]
        try await ImportScreen.open(fixtures, in: shape) { page in
            page.importer.paste([], pdfs: [ImportScreen.pdfWithoutText()])
            try await contactSupport(page, after: .noText)
            try await body(page)
        }
    }

    @Test("The mail has the support file alone while the switch is off, and sending it closes the sheet")
    func theMailWithoutTheCV() async throws {
        try await afterAPDF(mail: "standIn") { page in
            #expect(page.importer.supportRequest?.attachesCV == false)
            #expect(page.screen.shows(attachPDF))
            try await page.screen.wait(for: write)
            try page.screen.tap(write)
            try await page.screen.wait(for: "PrestoCV-support.txt")
            #expect(page.screen.shows("support@prestocv.app"))
            #expect(page.screen.shows("Help with "))
            #expect(!page.screen.shows("cv.pdf"))
            try page.screen.tap("Send")
            try await page.screen.wait(for: choosePDF)
            #expect(page.importer.supportRequest == nil)
        }
    }

    @Test("With the switch on the mail has the CV too, also when a first mail failed")
    func theMailWithTheCV() async throws {
        try await afterAPDF(mail: "standIn") { page in
            try await page.screen.wait(for: write)
            try page.screen.tap(attachPDF)
            try await page.screen.wait("The switch is on") { page.importer.supportRequest?.attachesCV == true }
            try page.screen.tap(write)
            try await page.screen.wait(for: "cv.pdf")
            #expect(page.screen.shows("application/pdf"))
            try page.screen.tap("Fail")
            try await page.screen.wait(for: String(localized: "support.mail.failed"))
            #expect(page.importer.supportRequest?.attachesCV == true)
            try page.screen.tap(write)
            try await page.screen.wait(for: "cv.pdf")
        }
    }

    @Test("A scan that read nothing offers the scanned CV")
    func theScannedCV() async throws {
        try await ImportScreen.open(["-PrestoCVNextScanPages", "blank", "-PrestoCVNextMail", "standIn"]) { page in
            try await page.scan(thenTap: "Save")
            try await contactSupport(page, after: .scanEmpty)
            #expect(page.screen.shows(attachScan))
            #expect(!page.screen.shows(attachPDF))
        }
    }

    @Test("A camera that stopped has no CV to attach, and Cancel goes back to the import")
    func noCVToAttach() async throws {
        try await ImportScreen.open(["-PrestoCVNextScanPages", "europass", "-PrestoCVNextMail", "standIn"]) { page in
            try await page.scan(thenTap: "Fail")
            try await contactSupport(page, after: .scanFailed)
            try await page.screen.wait(for: write)
            #expect(!page.screen.shows(attachScan))
            #expect(!page.screen.shows(attachPDF))
            try page.screen.tap(cancel)
            try await page.screen.wait(for: choosePDF)
            #expect(page.importer.supportRequest == nil)
        }
    }

    @Test("With no account in Mail the sheet gives the address and shares the file", .pasteboardToItself)
    func withoutMail() async throws {
        try await afterAPDF(mail: "none") { page in
            try await page.screen.wait(for: String(localized: "support.noMail"))
            #expect(!page.screen.shows(write))
            UIPasteboard.general.string = ""
            try page.screen.tap(String(localized: "support.copyAddress"))
            #expect(UIPasteboard.general.string == "support@prestocv.app")
            try await page.screen.wait(for: String(localized: "support.copied"))
            try page.screen.tap(String(localized: "support.share"))
            try await page.screen.wait(for: "PrestoCV-support.txt")
        }
    }

    @Test("At the largest text size the texts, the switch and Write to Support show whole, and the sheet scrolls")
    func theLargestText() async throws {
        try await afterAPDF(mail: "standIn", in: .longFormAtTheLargestText) { page in
            try await page.screen.wait(for: write)
            page.expectTheSheetAtTheLargestText()
            page.expectWhole(line)
            page.expectWhole(String(localized: "import.support.attach.footer"), style: .footnote)
            page.expectWhole(attachPDF)
            page.expectWhole(write)
            page.expectWithinTheWidth(cancel)
            #expect(page.screen.isEnabled(attachPDF))
            #expect(page.screen.isEnabled(cancel))
            try page.expectTheSheetToScroll()
            try page.screen.tap(write)
            try await page.screen.wait(for: "PrestoCV-support.txt")
        }
    }
}
#endif
