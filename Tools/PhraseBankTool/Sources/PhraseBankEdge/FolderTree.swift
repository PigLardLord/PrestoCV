import Foundation
import PhraseBankPublishing

/// The files of a folder. A link is refused wherever it is under the folder, on the way to a file too: what it leads to
/// may not be what is published. The folder itself is the one the person named, and may be a link.
public struct FolderTree: BankTree {
    private let root: String

    public init(_ root: String) { self.root = root }

    public func paths(under folder: String) throws -> [String] {
        guard try isReached(folder) else { return [] }
        let listing = try listing(under: folder)
        if let odd = (listing.links + listing.misnamed).first {
            throw EdgeFailure("\(root)/\(odd): neither a file nor a folder")
        }
        return listing.files
    }

    public func listing(under folder: String) throws -> TreeListing {
        var files: [String] = [], links: [String] = [], misnamed: [String] = []
        func collect(_ path: String) throws {
            switch try LocalFile.kind(of: root + "/" + path) {
            case .typeRegular: files.append(path)
            case .typeDirectory:
                for name in try FileManager.default.contentsOfDirectory(atPath: root + "/" + path) {
                    try collect(path.isEmpty ? name : path + "/" + name)
                }
            // The folder has just named it, so its name is not the one that was read.
            case nil: if path != folder { misnamed.append(path) }
            default: links.append(path)
            }
        }
        try collect(folder)
        return TreeListing(files: files, links: links, misnamed: misnamed)
    }

    public func bytes(of path: String, limit: Int) throws -> Data? {
        let folder = path.split(separator: "/").dropLast().joined(separator: "/")
        return try isReached(folder) ? LocalFile.bytes(of: root + "/" + path, limit: limit) : nil
    }

    /// Whether every part of the path of a folder is there. One that is no folder, such as a link to one, throws.
    private func isReached(_ folder: String) throws -> Bool {
        var path = root
        for name in folder.split(separator: "/") {
            path += "/" + name
            guard let kind = try LocalFile.kind(of: path) else { return false }
            guard kind == .typeDirectory else { throw EdgeFailure("\(path): not a folder") }
        }
        return true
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
