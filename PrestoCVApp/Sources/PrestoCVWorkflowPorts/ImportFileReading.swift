import Foundation

/// One URL handed to the import screen, as the adapter captured it when it came. Two received files may be the same
/// file: the adapter counts them and lets the file go when the last one of that file is released. The view model never
/// asks the file system anything.
public struct ReceivedFile: Sendable, Hashable {
    /// Unique among the files an adapter received; the adapter chooses it.
    public let id: Int
    /// The URL as it was handed over.
    public let url: URL

    public init(id: Int, url: URL) {
        self.id = id
        self.url = url
    }
}

/// Reads the PDF of a file the person chose, and lets the file go. The import screen owns this port (R3); its adapter
/// is `ImportFileAdapter`, in `PrestoCVImportFiles`. Contents, layer and allowed imports: docs/architecture/modules.md.
///
/// Each received file has its own start and its own stop, as security-scoped access has: `receive` starts, `release`
/// stops, once for each file.
public protocol ImportFileReading: Sendable {
    /// Called once for each URL handed to the screen, before the file is read or let go. The adapter captures here,
    /// once, whatever identity of the file it needs. It may wait for the file system, so the screen awaits it off the
    /// main actor (R19), and asks for a release only once the receive it follows has ended.
    func receive(_ url: URL) async -> ReceivedFile
    /// The bytes of the PDF of `file`, read within the size bound of the import. It does not let the file go: `release`
    /// does. A file above the bound throws `ImportFailure.tooLarge`, one that cannot be read `ImportFailure.fileNotRead`;
    /// a cancelled task stays a `CancellationError` (R3, R7).
    func readPDF(of file: ReceivedFile) async throws -> Data
    /// The bytes of the ZIP of LinkedIn's data archive in `file`, read within the bound of an archive (#166). It does not
    /// let the file go. A file above the bound throws `ImportFailure.tooLarge`, one that cannot be read
    /// `ImportFailure.fileNotRead`; a cancelled task stays a `CancellationError`.
    func readArchive(of file: ReceivedFile) async throws -> Data
    /// Called exactly once for each received file: after the import that reads it has ended, however it ended (success,
    /// failure, cancel, the screen gone), or at once when the screen does not read it (a second file while an import
    /// runs). Nothing of the file is kept (ADR 0027). It may remove a copy, so the screen awaits it off the main actor
    /// (R19).
    func release(_ file: ReceivedFile) async
}
