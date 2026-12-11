import Foundation

/// What the shell asks when a file is opened in the app while the open CV's text cannot be stored as it is
/// (`ShellNavigationModel.receive(file:)`): a code, which the view puts in words (R13).
public enum OpenedFileQuestion: Hashable, Sendable {
    /// Keep editing, and the file is let go, or discard the edits the store does not have and import the file. The
    /// status is why the text cannot be stored, and the kind what the file holds, for the question to say.
    case keepEditingOrDiscard(SaveStatus, OpenedFileKind)
}

/// What a file opened in the app holds, told by the extension of its name as the system tells its type: LinkedIn's data
/// archive for a ZIP (#166), and a PDF for any other file, as the PDF is the one other type the app opens.
public enum OpenedFileKind: Hashable, Sendable {
    case pdf
    case linkedInArchive

    init(of url: URL) {
        self = url.pathExtension.lowercased() == "zip" ? .linkedInArchive : .pdf
    }
}
