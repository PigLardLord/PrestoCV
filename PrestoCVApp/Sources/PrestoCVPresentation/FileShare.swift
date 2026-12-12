import Foundation

/// One file the system's share sheet reads, from the moment it is written until the share sheet is done with it: the PDF
/// of an export (`PDFShare`) or the support file (`SupportShare`). The platform's share sheet reads `url`, shows
/// `fileName` in its stand-in, and calls `end` once, when it closes; the share removes its file then.
@MainActor
public protocol FileShare: AnyObject, Identifiable, Sendable {
    /// The file the share sheet reads.
    var url: URL { get }
    /// Every file the share sheet reads, `url` first: a share of one file has one.
    var urls: [URL] { get }
    /// The name of the file, as the share sheet shows it.
    var fileName: String { get }
    /// The share sheet is about to be shown: false when the share ended already, and nothing may then be shown. The
    /// platform's share sheet calls it right before it shows the sheet.
    func presented() -> Bool
    /// The share sheet closed, however it ended. Only the first call counts.
    func end(_ result: ShareResult)
}
