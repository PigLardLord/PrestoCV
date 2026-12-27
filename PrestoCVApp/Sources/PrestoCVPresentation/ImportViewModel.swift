import Foundation
import Observation
import PrestoCVWorkflowPorts

/// The import of the CV a person already has: a text typed or pasted, a PDF pasted, a PDF file they chose (#396), or
/// the pages they scanned with the camera (#167). One import runs at a time, in a task of the view model's own. Nothing
/// is stored: the draft goes to the editor, which stores it the first time it writes it (ADR 0027).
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
    /// Whether the device's camera scans documents, so that a scan can start (#167). Read once.
    public let canScan: Bool
    /// Whether the camera is open, until it hands over the pages saved, stops or is cancelled.
    public private(set) var isScanning = false
    /// The sheet that writes to support about a failed import (#680), from Contact Support until it closes. The sheet
    /// presents from this, never from the alert's closing.
    public private(set) var supportRequest: ImportSupportViewModel?

    /// A text with no letter in it is no CV, and nothing starts while an import runs or once the screen was let go.
    public var canImportText: Bool { text.contains(where: \.isLetter) && status != .importing && !discarded }

    // MARK: - State

    @ObservationIgnored private let importer: any CVImporting
    @ObservationIgnored private let scanning: any DocumentScanning
    /// Makes the Contact support screen of a request: its own for each, over the same file, address and mail as Settings.
    @ObservationIgnored private let makeSupport: @MainActor () -> SupportViewModel
    /// The CV of the import running, which a failure of the right kind keeps (`retained`)
    @ObservationIgnored private var candidate: RetainedCV?
    /// The CV of the failed import, in memory only, until OK, a new import, Contact Support (which hands it to the
    /// request) or the end of the screen
    @ObservationIgnored private var retained: RetainedCV?
    /// Receives, reads and lets go the files of the imports, off the main actor and in the order they came.
    @ObservationIgnored let files: FileHolder
    @ObservationIgnored private var running: Task<Void, Never>?
    /// Counts the intents that start or end an import: a task publishes only while it holds the latest one.
    @ObservationIgnored private var generation = 0
    /// Set for good once the shell let the screen go (`discard()`): no later intent starts or shows anything.
    @ObservationIgnored private var discarded = false
    /// Set while the person is asked whether the app may use the camera, so that a second tap asks nothing more
    @ObservationIgnored private var askingCamera = false

    /// Does no I/O and starts nothing.
    public init(
        importer: any CVImporting, files: any ImportFileReading, scanning: any DocumentScanning,
        makeSupport: @escaping @MainActor () -> SupportViewModel
    ) {
        self.makeSupport = makeSupport
        self.importer = importer
        self.files = FileHolder(files: files)
        self.scanning = scanning
        canScan = scanning.canScan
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
        start(from: .pasted, releasing: nil, keeping: nil) { try await importer.importCV(fromText: text) }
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
        start(from: .file, releasing: hold, keeping: nil) { [weak self] in
            let data: Data
            do { data = try await files.read(hold) } catch {
                throw Self.readFailure(error)
            }
            try Task.checkCancellation()
            // Kept in memory for the problem to take, if it is one that offers the CV to support
            self?.candidate = .pdf(data)
            return try await importer.importCV(fromPDF: data)
        }
        return hold.receipt
    }

    /// The ZIP of LinkedIn's data archive the person chose or opened in the app (#166). It is held as a PDF file is: read by
    /// the import task, within the size bound of an archive, and released when the task ends, however it ended. Nothing of
    /// it is kept.
    /// - Returns: The end of the receive, as `importFile(at:)`'s.
    @discardableResult
    public func importLinkedInArchive(at url: URL) -> FileReceipt {
        let hold = files.hold(url)
        guard status != .importing, !discarded else {
            files.letGo(hold)
            return hold.receipt
        }
        let importer = importer, files = files
        start(from: .linkedIn, releasing: hold, keeping: nil) {
            let data: Data
            do { data = try await files.readArchive(hold) } catch {
                throw Self.readFailure(error)
            }
            try Task.checkCancellation()
            return try await importer.importCV(fromLinkedInArchive: data)
        }
        return hold.receipt
    }

    /// A file opened in the app from another app (`ShellNavigationModel.receive(file:)`): a PDF goes to the import of a
    /// PDF, and any other file to the same import as LinkedIn's archive chosen from its row (`OpenedFileKind`).
    /// - Returns: The end of the receive, as `importFile(at:)`'s.
    @discardableResult
    func importOpenedFile(at url: URL) -> FileReceipt {
        switch OpenedFileKind(of: url) {
        case .pdf: importFile(at: url)
        case .linkedInArchive: importLinkedInArchive(at: url)
        }
    }

    /// The system could not hand over the file the person chose: the screen tells them, as for a file it could not read.
    /// While an import runs, or once the screen was let go, nothing changes.
    public func fileNotOpened() {
        guard status != .importing, !discarded else { return }
        source = .file
        result = nil
        status = .failed(.fileNotRead)
    }

    /// "Scan a CV": the camera opens once the app may use it, or the screen says that the person did not allow it, or
    /// that the device turns it off, with the text kept. Nothing happens on a device whose camera cannot scan, while
    /// the camera is open or an import runs, or once the screen was let go; an answer that comes after that opens
    /// nothing.
    public func scan() {
        guard canScan, !askingCamera, !isScanning, status != .importing, !discarded else { return }
        askingCamera = true
        let scanning = scanning
        Task { [weak self] in
            let access = await scanning.cameraAccess()
            self?.cameraAnswered(access)
        }
    }

    /// "Scan Again", in the alert of a scan that gave no CV (#916): the problem goes, as OK takes it away, and the
    /// camera opens as for the first scan, with the text kept. Nothing happens for a problem that offers no other
    /// scan.
    public func scanAgain() {
        guard case .failed(let problem) = status, problem.offersAnotherScan, !discarded else { return }
        end()
        scan()
    }

    /// The pages the person saved in the camera: the camera closes, and they go to the import as a scan, which counts them
    /// before it encodes or reads any (#167). While an import runs, or once the screen was let go, nothing starts.
    public func importScan(_ pages: any ScannedPages) {
        isScanning = false
        guard status != .importing, !discarded else { return }
        let importer = importer
        start(from: .scan, releasing: nil, keeping: .pages(pages)) { try await importer.importCV(fromScan: pages) }
    }

    /// The camera stopped before it handed over any page: the camera closes, and the screen says the scan was not saved,
    /// with the text kept. While an import runs, or once the screen was let go, nothing changes but the camera.
    public func scanFailed() {
        isScanning = false
        guard status != .importing, !discarded else { return }
        scanGaveNoDraft(.scanFailed)
    }

    /// The camera closed: the person cancelled it, or it handed over the pages or stopped. Nothing else changes.
    public func scanEnded() {
        isScanning = false
    }

    /// The import running stops, with nothing to tell; its late result is dropped.
    public func cancel() {
        guard status == .importing else { return }
        running?.cancel()
        running = nil
        generation += 1
        candidate = nil          // the late end of the task is dropped by the generation guard, which would not clear it
        end()
    }

    /// The shell let the screen go, as it shows something else: the import running stops as `cancel()` stops it, and
    /// no later intent starts an import or shows a problem. A paste or a file the system hands over late, after an
    /// asynchronous load, changes nothing; such a file is still received and released at once, as the port wants.
    func discard() {
        discarded = true
        isScanning = false
        cancel()
        candidate = nil
        retained = nil
        supportRequest?.departed()
        supportRequest = nil
    }

    /// What the alert of the failed import offers beside OK (#680): Contact Support, with the switch for the CV when the
    /// app kept it. Nil when there is no problem, or one whose message says what to do.
    public var supportOffer: SupportOffer? {
        guard case .failed(let problem) = status, problem.offersSupport else { return nil }
        return SupportOffer(cvKind: retained?.kind)
    }

    /// Whether the app holds the CV of the failed import for the person to attach.
    var keepsCV: Bool { retained != nil }

    /// Contact Support, in the alert: the problem goes, as OK takes it away, and the sheet opens from the request set
    /// here. `clearProblem()` then finds none and answers false, so the focus does not go back to the text under the
    /// sheet. The sheet holds the CV from now on.
    public func contactSupport() {
        guard supportOffer != nil, !discarded else { return }
        let cv = retained
        retained = nil
        supportRequest = ImportSupportViewModel(support: makeSupport(), cv: cv) { [weak self] request in
            self?.supportEnded(request)
        }
        end()
    }

    /// The sheet closed, by Cancel or by a swipe: the CV is dropped.
    public func supportDismissed() {
        guard let request = supportRequest else { return }
        supportRequest = nil
        request.departed()
    }

    /// A mail or a share of the sheet ended: the sheet closes.
    private func supportEnded(_ request: ImportSupportViewModel) {
        guard supportRequest === request else { return }
        supportDismissed()
    }

    /// The person read the problem: the screen is ready for another try, with the text kept.
    /// - Returns: Whether the box takes the keyboard back: true when this call cleared the problem of a text or a PDF
    ///   (`ImportProblem.returnsToText`); a scan's or the camera's leaves the keyboard down. The alert's closing can
    ///   tell it twice; the second call finds no problem and answers false, so the screen keeps the focus the first
    ///   call gave the box, and does not take it away (#691).
    public func clearProblem() -> Bool {
        guard case .failed(let problem) = status else { return false }
        end()
        return problem.returnsToText
    }

    /// The editor opened the draft: coming back to the screen does not open it again.
    public func opened() {
        guard status == .ready else { return }
        result = nil
        end()
    }

    // MARK: - Running

    /// The answer about the camera: the camera opens, or the screen says who keeps it closed, the person or the device.
    /// An answer that comes once an import runs or the screen was let go changes nothing.
    private func cameraAnswered(_ access: CameraAccess) {
        askingCamera = false
        guard status != .importing, !discarded else { return }
        switch access {
        case .allowed: isScanning = true
        case .denied: scanGaveNoDraft(.cameraDenied)
        case .restricted: scanGaveNoDraft(.cameraRestricted)
        }
    }

    /// A scan that ends before any import: the screen tells the problem of the scan, and keeps the text.
    private func scanGaveNoDraft(_ problem: ImportProblem) {
        source = .scan
        result = nil
        status = .failed(problem)
    }

    private func importPDF(_ data: Data) {
        guard status != .importing else { return }
        let importer = importer
        start(from: .file, releasing: nil, keeping: .pdf(data)) { try await importer.importCV(fromPDF: data) }
    }

    private func start(from source: ImportSource, releasing hold: FileHold?, keeping cv: RetainedCV?,
                       _ work: @escaping @MainActor () async throws -> ImportOutcome) {
        running?.cancel()
        generation += 1
        retained = nil
        candidate = cv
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
        defer { candidate = nil }
        switch ended {
        case .success(let outcome):
            result = ImportedDraft(outcome, from: source)
            status = .ready
        case .failure(let failure as ImportFailure):
            fail(ImportProblem(failure, from: source), from: source)
        case .failure(is CancellationError):
            end()                                          // ADR 0010: cancellation is not a failure
        case .failure:
            fail(.unreadable, from: source)
        }
    }

    /// The import gave no draft: the problem shows, and the CV is kept if the problem is one that offers it to support.
    private func fail(_ problem: ImportProblem, from source: ImportSource) {
        status = .failed(problem)
        retained = problem.keepsCV(from: source) ? candidate : nil
    }

    private func end() {
        status = .idle
        source = nil
        retained = nil
    }

    /// An import failure of the file port stays what it is; any other error of the file is `fileNotRead`.
    private static func readFailure(_ error: any Error) -> any Error {
        if error is ImportFailure || error is CancellationError { return error }
        return ImportFailure.fileNotRead
    }
}
