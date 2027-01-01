#if os(iOS)
@testable import PrestoCV
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit

/// The import's screen, from the text or the file the person gives to the draft or to the reason there is none. The
/// system's paste button, its file picker, the camera and the keyboard stay with the UI tests.
@MainActor
@Suite("The import reads what the person gives, or says why not", .keyboardToItself)
struct ImportViewTests {
    private let importButton = String(localized: "import.button")
    private let choosePDF = String(localized: "import.pdf.button")
    private let chooseArchive = String(localized: "import.linkedin.button")
    private let chooseZIP = String(localized: "import.linkedin.choose")
    /// The words of the guide's four steps, in order
    private static let stepWords = [
        String(localized: "import.linkedin.step1"), String(localized: "import.linkedin.step2"),
        String(localized: "import.linkedin.step3"), String(localized: "import.linkedin.step4"),
    ]
    /// What VoiceOver reads of each step: its number, then its words
    private let steps = stepWords.enumerated().map { "\($0.offset + 1). \($0.element)" }
    private let reading = String(localized: "import.reading")
    private let cancel = String(localized: "import.cancel")
    private let scanAgain = String(localized: "import.error.scanAgain")
    private let okay = String(localized: "import.error.ok")

    @Test("The ways to import stand from the text to the files, all named, and the placeholder is not read")
    func theRowsInOrder() async throws {
        try await ImportScreen.open(["-PrestoCVNextScanPages", "europass"]) { page in
            let rows = [
                importButton, String(localized: "import.text.title"), choosePDF, chooseArchive,
                String(localized: "import.pdf.footer"), String(localized: "import.privacy"),
            ]
            #expect(Set(rows).isSubset(of: page.screen.names), "The screen reads \(page.screen.names)")
            // The names come in the order UIKit keeps its views, so the frames tell what stands above what
            let places = rows.map { page.screen.frame(of: $0).minY }
            #expect(zip(places, places.dropFirst()).allSatisfy { $0 < $1 }, "\(rows) stand at \(places)")
            #expect(!page.screen.reads(String(localized: "import.text.placeholder")), "The placeholder is for the eye")
            // The header has the same words, so the box is asked for by its own name
            #expect(page.screen.text(in: String(localized: "import.text.title")) != nil, "The box has its name")
        }
    }

    @Test("The import offers no scan, also where the camera scans: the ways to start a CV offer it")
    func noRowForTheScan() async throws {
        try await ImportScreen.open(["-PrestoCVNextScanPages", "europass"]) { page in
            #expect(page.importer.canScan)
            #expect(page.screen.shows(choosePDF))
            #expect(!page.screen.shows(String(localized: "start.scan")))
        }
    }

    @Test("Scan again in the alert of a scan opens the camera, whatever went wrong", arguments: [
        ("blank", "Save", ImportProblem.scanEmpty), ("eleven", "Save", .scanTooManyPages),
        ("europass", "Fail", .scanFailed),
    ])
    func aFailedScanCanBeScannedAgain(pages: String, button: String, problem: ImportProblem) async throws {
        try await ImportScreen.open(["-PrestoCVNextScanPages", pages]) { page in
            page.importer.text = "Leeds"
            try await page.scan(thenTap: button)
            try await page.waitForAlert(of: problem)
            #expect(page.screen.shows(String(localized: "import.error.contactSupport")) == problem.offersSupport)
            try page.screen.tap(scanAgain)
            try await page.screen.wait(for: "Save")
            #expect(page.importer.isScanning && page.importer.status == .idle)
            try page.screen.tap("Cancel")
            try await page.screen.wait(for: choosePDF)
            #expect(page.importer.text == "Leeds", "The text stays")
        }
    }

    @Test("Digits alone start no import, and a letter does")
    func digitsAreNoCV() async throws {
        try await ImportScreen.open([]) { page in
            page.importer.text = "2019 2024 +44"
            try await page.screen.stays("Import waits for a letter") { !page.screen.isEnabled(importButton) }
            page.importer.text = "2019 2024 +44 L"
            try await page.screen.wait("Import can be chosen") { page.screen.isEnabled(importButton) }
        }
    }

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
            page.importer.text = "Leeds"
            page.importer.paste([], pdfs: [ImportScreen.pdfWithoutText()])
            try await page.waitForAlert(of: .noText)
            #expect(!page.screen.shows(String(localized: "import.error.openSettings")), "Settings cannot help here")
            #expect(!page.screen.shows(scanAgain), "No camera made this PDF")
            try page.screen.tap(okay)
            try await page.screen.wait("The form is ready again") { page.importer.status == .idle }
            try await page.screen.wait(for: choosePDF)
            #expect(page.importer.text == "Leeds", "The text stays")
        }
    }

    @Test("A scan that gives no CV says why and keeps the text", arguments: [
        ("blank", "Save", ImportProblem.scanEmpty), ("eleven", "Save", .scanTooManyPages),
        ("europass", "Fail", .scanFailed),
    ])
    func aScanWithoutACV(pages: String, button: String, problem: ImportProblem) async throws {
        try await ImportScreen.open(["-PrestoCVNextScanPages", pages]) { page in
            page.importer.text = "Leeds"
            try await page.scan(thenTap: button)
            try await page.waitForAlert(of: problem)
            try await backToTheText(page)
        }
    }

    @Test("Cancelling the camera leaves the import as it was")
    func theCameraIsCancelled() async throws {
        try await ImportScreen.open(["-PrestoCVNextScanPages", "europass"]) { page in
            page.importer.text = "Leeds"
            try await page.scan(thenTap: "Cancel")
            try await page.screen.wait(for: choosePDF)
            #expect(page.importer.text == "Leeds", "The text stays")
            #expect(!page.importer.isScanning)
            #expect(page.importer.status == .idle)
        }
    }

    @Test("A camera the app may not use says who decided, and only the person's own no offers Settings", arguments: [
        ("denied", ImportProblem.cameraDenied, true), ("restricted", .cameraRestricted, false),
    ])
    func theCameraMayNotBeUsed(access: String, problem: ImportProblem, offersSettings: Bool) async throws {
        try await ImportScreen.open(["-PrestoCVNextScanPages", access]) { page in
            page.importer.text = "Leeds"
            page.importer.scan()
            try await page.waitForAlert(of: problem)
            #expect(!page.screen.shows(scanAgain), "Another scan could not open the camera either")
            #expect(page.screen.shows(String(localized: "import.error.openSettings")) == offersSettings)
            #expect(!page.importer.isScanning, "No camera opens")
            try await backToTheText(page)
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
            page.importer.text = "Leeds"
            try await openThePicker(page)
            try page.screen.tap(button)
            try await page.waitForAlert(of: problem)
            try await backToTheText(page)
            #expect(page.screen.isEnabled(chooseArchive), "The archive can be chosen again")
        }
    }

    @Test("Cancel closes the guide with no file picker after it")
    func theGuideIsCancelled() async throws {
        try await ImportScreen.open(["-PrestoCVNextArchive", "linkedin"]) { page in
            try page.screen.tap(chooseArchive)
            try await page.screen.wait(for: steps[0])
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

    @Test("At the largest text size the row and the steps show whole, the sheet scrolls, and Choose the ZIP works")
    func theGuideAtTheLargestText() async throws {
        let fixtures = ["-PrestoCVNextArchive", "linkedin"]
        try await ImportScreen.open(fixtures, in: .longFormAtTheLargestText) { page in
            page.expectWhole(chooseArchive)
            try page.screen.tap(chooseArchive)
            try await page.screen.wait(for: steps[0])
            page.expectTheSheetAtTheLargestText()
            for (number, words) in Self.stepWords.enumerated() {
                // The number stands on a line of its own over the words
                page.expectWhole(steps[number], drawn: "\(number + 1)\n\(words)")
            }
            page.expectWhole(chooseZIP)
            #expect(page.screen.frame(of: chooseZIP).height > 43.99, "Choose the ZIP is as tall as a tap target")
            #expect(page.screen.isEnabled(chooseZIP))
            try page.expectTheSheetToScroll()
            try page.expectTheEndOfTheSheet(String(localized: "import.linkedin.footer"), clearOf: chooseZIP)
            try page.screen.tap(chooseZIP)
            try await page.screen.wait(for: "Fail")
        }
    }

    /// OK closes the alert, and the form is back with the text the person had.
    private func backToTheText(_ page: ImportScreen) async throws {
        try page.screen.tap(okay)
        try await page.screen.wait("The form is ready again") { page.importer.status == .idle }
        try await page.screen.wait(for: choosePDF)
        #expect(page.importer.text == "Leeds", "The text stays")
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
        try await page.screen.wait(for: steps[0])
        #expect(Set(steps).isSubset(of: page.screen.names), "Each step has its number: \(page.screen.names)")
        let places = steps.map { page.screen.frame(of: $0).minY }
        #expect(zip(places, places.dropFirst()).allSatisfy { $0 < $1 }, "The steps are in order: \(places)")
        try page.screen.tap(chooseZIP)
        try await page.screen.wait(for: "Fail")
    }
}
#endif
