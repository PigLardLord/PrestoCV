import Foundation

/// What the shell asks when a file is opened in the app while the open CV's text cannot be stored as it is
/// (`ShellNavigationModel.receive(file:)`): a code, which the view puts in words (R13).
public enum OpenedFileQuestion: Hashable, Sendable {
    /// Keep editing, and the file is let go, or discard the edits the store does not have and import the file. The
    /// status is why the text cannot be stored, and the kind what the file holds, for the question to say.
    case keepEditingOrDiscard(SaveStatus, OpenedFileKind)
}

/// What a file opened in the app holds, told by its type as the system tells it, from the extension of its name: a PDF
/// for a PDF, and LinkedIn's data archive (#166) for any other file. The app opens PDFs and ZIPs, and the system hands
/// over as ZIPs the files built on one (a .docx, an .epub) and may hand over a ZIP with no extension: each of these goes
/// to the archive's import, which tells the person that the file is not LinkedIn's, never that a PDF could not be read.
public enum OpenedFileKind: Hashable, Sendable {
    case pdf
    case linkedInArchive

    init(of url: URL) {
        self = url.pathExtension.lowercased() == "pdf" ? .pdf : .linkedInArchive
    }
}
