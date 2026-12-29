import Foundation
import PhraseBankPublishing

/// The files of a folder. A link is refused wherever it is: what it leads to may not be what is published.
public struct FolderTree: BankTree {
    private let root: String

    public init(_ root: String) { self.root = root }

    public func paths(under folder: String) throws -> [String] {
        var paths: [String] = []
        try collect(folder, into: &paths)
        return paths.sorted()
    }

    private func collect(_ folder: String, into paths: inout [String]) throws {
        let path = root + "/" + folder
        guard try LocalFile.kind(of: path) != nil else { return }
        for name in try FileManager.default.contentsOfDirectory(atPath: path) {
            let inside = folder.isEmpty ? name : folder + "/" + name
            switch try LocalFile.kind(of: root + "/" + inside) {
            case .typeDirectory: try collect(inside, into: &paths)
            case .typeRegular: paths.append(inside)
            default: throw EdgeFailure("\(root)/\(inside): neither a file nor a folder")
            }
        }
    }

    public func bytes(of path: String, limit: Int) throws -> Data? {
        try LocalFile.bytes(of: root + "/" + path, limit: limit)
    }
}

enum LocalFile {
    /// What stands at a path, a link as a link; nil when nothing does.
    static func kind(of path: String) throws -> FileAttributeType? {
        do {
            return try FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    /// A regular file, read up to `limit` plus one byte; nil when it is not there.
    static func bytes(of path: String, limit: Int) throws -> Data? {
        guard let kind = try kind(of: path) else { return nil }
        guard kind == .typeRegular else { throw EdgeFailure("\(path): not a file") }
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        defer { handle.closeFile() }
        return try handle.read(upToCount: limit + 1) ?? Data()
    }

    static func write(_ bytes: Data, to path: String, replacing: Bool) throws {
        if !replacing, let there = try self.bytes(of: path, limit: bytes.count) {
            guard there == bytes else { throw EdgeFailure("\(path): there already, with other bytes") }
            return
        }
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: url, options: .atomic)
    }
}
