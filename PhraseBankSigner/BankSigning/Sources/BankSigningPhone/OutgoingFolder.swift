import BankSigning
import Foundation

/// The adapter of `OutgoingFiles`: a folder of its own that holds one file, the last one made.
public struct OutgoingFolder: OutgoingFiles {
    private let folder: URL

    /// - Parameter folder: used for nothing else, since each call empties it.
    public init(_ folder: URL) {
        self.folder = folder
    }

    @concurrent
    public func place(_ bytes: Data, named name: String) async throws -> URL {
        let files = FileManager.default
        if files.fileExists(atPath: folder.path) { try files.removeItem(at: folder) }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(name)
        try bytes.write(to: file, options: .atomic)
        return file
    }
}
