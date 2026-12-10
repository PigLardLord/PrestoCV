import Foundation
import Observation
import PrestoCVWorkflowPorts

/// The import of the CV a person already has: a text typed or pasted, a PDF pasted, or a PDF file they chose (#396).
/// One import runs at a time, in a task of the view model's own. Nothing is stored: the draft goes to the editor, which
/// stores it the first time it writes it (ADR 0027).
@MainActor
@Observable
public final class ImportViewModel {

    /// The text to import, as the person typed or pasted it. A failed import keeps it.
    public var text = ""
    /// Where the text of the import running, failed or ready came from; nil while idle.
    public private(set) var source: ImportSource?
    public private(set) var status: ImportStatus = .idle
    /// The draft of the last import, until the editor opened it.
    public private(set) var result: ImportedDraft?

    /// A text with no letter in it is no CV, and nothing starts while an import runs or once the screen was let go.
    public var canImportText: Bool { text.contains(where: \.isLetter) && status != .importing && !discarded }

    // MARK: - State

    @ObservationIgnored private let importer: any CVImporting
    /// Receives, reads and lets go the files of the imports, off the main actor and in the order they came.
    @ObservationIgnored let files: FileHolder
    @ObservationIgnored private var running: Task<Void, Never>?
    /// Counts the intents that start or end an import: a task publishes only while it holds the latest one.
    @ObservationIgnored private var generation = 0
    /// Set for good once the shell let the screen go (`discard()`): no later intent starts or shows anything.
    @ObservationIgnored private var discarded = false

    /// Does no I/O and starts nothing.
    public init(importer: any CVImporting, files: any ImportFileReading) {
        self.importer = importer
        self.files = FileHolder(files: files)
    }

    // MARK: - Intents

    /// What the person pasted: the PDFs and the strings of the clipboard's items. A PDF, such as one copied in Files, goes
    /// to the import as a PDF, like a file, and the text stays as it was: it wins over strings pasted with it, as it is
    /// the whole document. Otherwise the strings take the place of the text, one per line. A paste of nothing changes
    /// nothing, and so does a paste the system delivers after the screen was let go.
    public func paste(_ strings: [String], pdfs: [Data]) {
        guard !discarded else { return }
        if let pdf = pdfs.first {
            importPDF(pdf)
            return
        }
        let pasted = strings.joined(separator: "\n")
        guard !pasted.isEmpty else { return }
        text = pasted
    }

    public func importText() {
        guard canImportText else { return }
        let text = text, importer = importer
        start(from: .pasted, releasing: nil) { try await importer.importCV(fromText: text) }
    }

    /// A PDF file the person chose or opened in the app. The port receives it first, off the main actor. If an import
    /// runs, or the screen was let go before the picker handed the file over, the file is not read and is released once
    /// received; otherwise the import task reads it and releases it when the task ends, however the import ended, also
    /// when the view model is gone. The view model never decides which files are the same.
    /// - Returns: The end of the receive, after which a part that handed the file over may let its own hold go.
    @discardableResult
    public func importFile(at url: URL) -> FileReceipt {
        let hold = files.hold(url)
        guard status != .importing, !discarded else {
            files.letGo(hold)
            return hold.receipt
        }
        let importer = importer, files = files
        start(from: .file, releasing: hold) {
            let data: Data
            do { data = try await files.read(hold) } catch {
                throw Self.readFailure(error)
            }
            try Task.checkCancellation()
            return try await importer.importCV(fromPDF: data)
        }
        return hold.receipt
    }

    /// The system could not hand over the file the person chose: the screen tells them, as for a file it could not read.
    /// While an import runs, or once the screen was let go, nothing changes.
    public func fileNotOpened() {
        guard status != .importing, !discarded else { return }
        source = .file
        result = nil
        status = .failed(.fileNotRead)
    }

    /// The import running stops, with nothing to tell; its late result is dropped.
    public func cancel() {
        guard status == .importing else { return }
        running?.cancel()
        running = nil
        generation += 1
        end()
    }

    /// The shell let the screen go, as it shows something else: the import running stops as `cancel()` stops it, and
    /// no later intent starts an import or shows a problem. A paste or a file the system hands over late, after an
    /// asynchronous load, changes nothing; such a file is still received and released at once, as the port wants.
    func discard() {
        discarded = true
        cancel()
    }

    /// The person read the problem: the screen is ready for another try, with the text kept.
    /// - Returns: Whether the box takes the keyboard back: true when this call cleared a problem. The alert's closing
    ///   can tell it twice; the second call finds no problem and answers false, so the screen keeps the focus the first
    ///   call gave the box, and does not take it away (#691).
    public func clearProblem() -> Bool {
        guard case .failed = status else { return false }
        end()
        return true
    }

    /// The editor opened the draft: coming back to the screen does not open it again.
    public func opened() {
        guard status == .ready else { return }
        result = nil
        end()
    }

    // MARK: - Running

    private func importPDF(_ data: Data) {
        guard status != .importing else { return }
        let importer = importer
        start(from: .file, releasing: nil) { try await importer.importCV(fromPDF: data) }
    }

    private func start(from source: ImportSource, releasing hold: FileHold?,
                       _ work: @escaping @MainActor () async throws -> ImportOutcome) {
        running?.cancel()
        generation += 1
        let mine = generation
        self.source = source
        result = nil
        status = .importing
        running = Task { [weak self, files] in
            let ended: Result<ImportOutcome, any Error>
            do { ended = .success(try await work()) } catch { ended = .failure(error) }
            self?.finish(mine, ended, from: source)
            // After the draft or the problem is published; the task holds the files, not the view model. Nothing above
            // throws, so the file is let go however the import ended.
            if let hold { files.letGo(hold) }
        }
    }

    private func finish(_ mine: Int, _ ended: Result<ImportOutcome, any Error>, from source: ImportSource) {
        guard mine == generation else { return }
        running = nil
        switch ended {
        case .success(let outcome):
            result = ImportedDraft(outcome, from: source)
            status = .ready
        case .failure(let failure as ImportFailure):
            status = .failed(ImportProblem(failure))
        case .failure(is CancellationError):
            end()                                          // ADR 0010: cancellation is not a failure
        case .failure:
            status = .failed(.unreadable)
        }
    }

    private func end() {
        status = .idle
        source = nil
    }

    /// An import failure of the file port stays what it is; any other error of the file is `fileNotRead`.
    private static func readFailure(_ error: any Error) -> any Error {
        if error is ImportFailure || error is CancellationError { return error }
        return ImportFailure.fileNotRead
    }
}
