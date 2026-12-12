import Foundation
import PrestoCVWorkflowPorts

/// One share of the sheet's PDF: the file written for it, from the moment it is written until the system's share sheet
/// is done with it. The platform's share sheet reads `url` and calls `end` when it closes. The file is removed then, or
/// when the share goes, whichever comes first. The share sheet's side holds the share until it calls `end`, so the
/// share outlives a refresh and the end of the export sheet while a share sheet still reads the file.
@MainActor
public final class PDFShare: FileShare {
    /// The export that made the PDF.
    let export: ExportID
    /// The file the share sheet reads.
    public let url: URL
    public var urls: [URL] { [url] }
    /// The name of the file, as the share sheet shows it.
    public let fileName: String
    private let file: SharedFile
    private let files: any ExportFileSharing
    /// The sheet the share was opened from; it is told how the share ended while it is there.
    private weak var sheet: ExportSheetViewModel?
    private var ended = false

    init(file: SharedFile, fileName: String, export: ExportID, files: any ExportFileSharing,
         sheet: ExportSheetViewModel) {
        self.export = export
        self.url = file.url
        self.fileName = fileName
        self.file = file
        self.files = files
        self.sheet = sheet
    }

    /// The share sheet is about to be shown: false when the share ended already.
    public func presented() -> Bool { !ended }

    /// The share sheet closed: the file goes, off the main actor (R19), and the sheet confirms a share that went
    /// through. Only the first call counts.
    public func end(_ result: ShareResult) {
        guard !ended else { return }
        ended = true
        let files = files, file = file
        Task { await files.remove(file) }
        sheet?.shareEnded(self, with: result)
    }

    /// A share that goes without an end, as when its share sheet was never shown, still removes its file.
    isolated deinit {
        guard !ended else { return }
        // A deinit cannot wait for the removal, and nothing of the share is left to run it for: a detached task, which
        // holds only the port and the file, removes it off the main actor (R19).
        let files = files, file = file
        Task.detached { await files.remove(file) }
    }
}
