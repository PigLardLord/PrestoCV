#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit

/// The import's screen, from the text or the file the person gives to the draft or to the reason there is none. The
/// system's paste button, its file picker, the camera and the keyboard stay with the UI tests.
@MainActor
@Suite("The import reads what the person gives, or says why not")
struct ImportViewTests {
    private let importButton = String(localized: "import.button")
    private let choosePDF = String(localized: "import.pdf.button")
    private let chooseArchive = String(localized: "import.linkedin.button")
    private let chooseZIP = String(localized: "import.linkedin.choose")
    private let firstStep = String(localized: "import.linkedin.step1")
    private let reading = String(localized: "import.reading")
    private let cancel = String(localized: "import.cancel")
    private let okay = String(localized: "import.error.ok")

    @Test("Import waits for a letter, then reads the text into a draft")
    func aTextBecomesADraft() async throws {
        try await ImportScreen.open([]) { page in
            #expect(!page.screen.isEnabled(importButton))
            page.importer.text = "Ines Calloway\nBaker\n\nExperience\nBaker, Example Bakery, 2019 – 2024"
            try await page.screen.wait("Import can be chosen") { page.screen.isEnabled(importButton) }
            try page.screen.tap(importButton)
            try await page.screen.wait("The text is read") { page.importer.status == .ready }
            #expect(page.importer.result?.review.source == .pasted)
        }
    }

    @Test("While a CV is read only Cancel is there, and it gives the text back")
    func cancelGivesTheTextBack() async throws {
        try await ImportScreen.open(["-PrestoCVNextHoldImport"]) { page in
            let text = "Ines Calloway\nBaker"
            page.importer.text = text
            try await page.screen.wait("Import can be chosen") { page.screen.isEnabled(importButton) }
            try page.screen.tap(importButton)
            try await page.screen.wait("The wait is told") { page.screen.reads(reading) }
            #expect(!page.screen.shows(choosePDF))
            try page.screen.tap(cancel)
            try await page.screen.wait(for: choosePDF)
            #expect(!page.screen.reads(reading))
            #expect(page.importer.text == text)
            #expect(page.importer.status == .idle)
        }
    }

    @Test("A PDF without text says what to do, and OK goes back to the form")
    func aPDFWithoutText() async throws {
        try await ImportScreen.open([]) { page in
            page.importer.paste([], pdfs: [ImportScreen.pdfWithoutText()])
            try await page.waitForAlert(of: .noText)
            try page.screen.tap(okay)
            try await page.screen.wait("The form is ready again") { page.importer.status == .idle }
            try await page.screen.wait(for: choosePDF)
        }
    }

    @Test("A scan that gives no CV says why", arguments: [
        ("blank", "Save", ImportProblem.scanEmpty), ("europass", "Fail", .scanFailed),
    ])
    func aScanWithoutACV(pages: String, button: String, problem: ImportProblem) async throws {
        try await ImportScreen.open(["-PrestoCVNextScanPages", pages]) { page in
            try await page.scan(thenTap: button)
            try await page.waitForAlert(of: problem)
        }
    }

    @Test("Cancelling the camera leaves the import as it was")
    func theCameraIsCancelled() async throws {
        try await ImportScreen.open(["-PrestoCVNextScanPages", "europass"]) { page in
            try await page.scan(thenTap: "Cancel")
            try await page.screen.wait(for: choosePDF)
            #expect(!page.importer.isScanning)
            #expect(page.importer.status == .idle)
        }
    }

    @Test("A camera the app may not use says who decided, and only the person's own no offers Settings", arguments: [
        ("denied", ImportProblem.cameraDenied, true), ("restricted", .cameraRestricted, false),
    ])
    func theCameraMayNotBeUsed(access: String, problem: ImportProblem, offersSettings: Bool) async throws {
        try await ImportScreen.open(["-PrestoCVNextScanPages", access]) { page in
            try page.screen.tap(String(localized: "import.scan.button"))
            try await page.waitForAlert(of: problem)
            #expect(page.screen.shows(String(localized: "import.error.openSettings")) == offersSettings)
        }
    }

    @Test("The guide to LinkedIn's archive shows its steps, and the chosen ZIP becomes a draft")
    func theArchiveBecomesADraft() async throws {
        try await ImportScreen.open(["-PrestoCVNextArchive", "linkedin"]) { page in
            try await openThePicker(page)
            try page.screen.tap("Choose")
            try await page.screen.wait("The archive is read", seconds: 30) { page.importer.status == .ready }
            #expect(page.importer.result?.review.source == .linkedIn)
        }
    }

    @Test("An archive with no profile, or one that cannot be opened, says so", arguments: [
        ("foreign", "Choose", ImportProblem.notLinkedIn), ("damaged", "Choose", .archiveUnreadable),
        ("linkedin", "Fail", .fileNotRead),
    ])
    func anArchiveWithoutACV(archive: String, button: String, problem: ImportProblem) async throws {
        try await ImportScreen.open(["-PrestoCVNextArchive", archive]) { page in
            try await openThePicker(page)
            try page.screen.tap(button)
            try await page.waitForAlert(of: problem)
        }
    }

    @Test("Cancel closes the guide with no file picker after it")
    func theGuideIsCancelled() async throws {
        try await ImportScreen.open(["-PrestoCVNextArchive", "linkedin"]) { page in
            try page.screen.tap(chooseArchive)
            try await page.screen.wait(for: firstStep)
            try page.screen.tap(cancel)
            let window = page.screen.window
            // The picker would open once the guide has gone
            try await page.screen.wait("The guide goes") { window.rootViewController?.presentedViewController == nil }
            try await page.screen.stays("No picker opens") {
                window.rootViewController?.presentedViewController == nil
            }
            #expect(page.screen.shows(choosePDF))
            #expect(page.importer.status == .idle)
        }
    }

    @Test("Choose a PDF opens the picker of files, and nothing changes when it goes")
    func thePickerOfPDFs() async throws {
        try await ImportScreen.open([]) { page in
            let window = page.screen.window
            try page.screen.tap(choosePDF)
            try await page.screen.wait("The picker opens") {
                window.rootViewController?.presentedViewController is UIDocumentPickerViewController
            }
            window.rootViewController?.dismiss(animated: false)
            try await page.screen.wait("The picker goes") { window.rootViewController?.presentedViewController == nil }
            #expect(page.screen.shows(choosePDF))
            #expect(page.importer.status == .idle)
        }
    }

    /// Goes through the guide to the stand-in of the file picker.
    private func openThePicker(_ page: ImportScreen) async throws {
        try page.screen.tap(chooseArchive)
        try await page.screen.wait(for: firstStep)
        #expect(page.screen.shows(String(localized: "import.linkedin.step4")))
        try page.screen.tap(chooseZIP)
        try await page.screen.wait(for: "Fail")
    }
}
#endif
