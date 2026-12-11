import Foundation
import PrestoCVDomain
import PrestoCVImporting
import PrestoCVIntegration
import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// A reader of a CV's language that never finds one, for the tests that never export.
struct NoDetectedLanguage: CVLanguageDetecting {
    func language(of cv: CV, among languages: [DocumentLanguage]) async -> DocumentLanguage? { nil }
}

/// An importer for the tests that never import.
struct NoImporter: CVTextImporting {
    func importText(_ text: String) throws -> ImportResult { throw ImportError.unreadable }
    func importPDF(_ data: Data) async throws -> ImportResult { throw ImportError.unreadable }
    func importLinkedInArchive(_ archive: Data) throws -> ImportResult { throw ImportError.unreadable }
    func importScan(pages: Int, pdf: () async throws -> Data) async throws -> ImportResult { throw ImportError.unreadable }
}

/// A device whose camera scans nothing, for the tests that never scan.
struct NoScanning: DocumentScanning {
    var canScan: Bool { false }

    func cameraAccess() async -> CameraAccess { .denied }
}

/// A file port for the tests that never import a file.
struct NoImportFiles: ImportFileReading {
    func receive(_ url: URL) async -> ReceivedFile { ReceivedFile(id: 0, url: url) }
    func readPDF(of file: ReceivedFile) async throws -> Data { throw ImportFailure.fileNotRead }
    func readArchive(of file: ReceivedFile) async throws -> Data { throw ImportFailure.fileNotRead }
    func release(_ file: ReceivedFile) async {}
}

/// A share file port for the tests that never share: a write fails, and a remove has nothing to remove.
struct NoExportFiles: ExportFileSharing {
    struct NotWritten: Error {}

    func write(_ pdf: Data, named fileName: String) async throws -> SharedFile { throw NotWritten() }
    func remove(_ file: SharedFile) async {}
}

/// An exporter for the tests that never export.
struct NoExporter: CVExporting {
    func export(_ snapshot: CV, language: DocumentLanguage) async throws -> ExportOutcome { throw ExportFailure.renderingFailed }
}

/// Background time for the tests that never leave the foreground: its hold asks the system for nothing.
struct NoBackgroundTime: BackgroundTime {
    @MainActor func hold() -> BackgroundHold { BackgroundHold(end: {}) }
}

/// A device that cannot write a mail, for the tests that do not write to support: no account in Mail.
struct NoMail: MailAvailability {
    @MainActor func canWriteMail() -> Bool { false }
}

/// A device that can write a mail: an account in Mail.
struct CanMail: MailAvailability {
    @MainActor func canWriteMail() -> Bool { true }
}

/// Look options for the tests that never show a look picker: no design to choose, and the default design's id.
struct FixedLookOptions: LookOptionsProviding {
    func options() -> LookOptions {
        LookOptions(designs: [], palettes: [], fontSchemes: [], defaultDesign: "professional", ownLooks: [:], status: .ready)
    }

    func changes() -> AsyncStream<LookOptions> {
        let (stream, continuation) = AsyncStream.makeStream(of: LookOptions.self)
        continuation.yield(options())
        continuation.finish()
        return stream
    }

    func retry() {}
}
