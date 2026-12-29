import Foundation
import PhraseBankPublishing
import PhraseBankUpdates

/// The tool's edge on a real machine: folders, a clone read with git, the live site, and swift-crypto.
public struct MachineEdge: PublishingEdge {
    public let cryptography: any BankCryptography = SwiftCryptoBankCryptography()

    public init() {}

    public func folder(_ path: String) -> any BankTree { FolderTree(path) }

    public func commit(_ commit: String, of repository: String, on branch: String) throws -> any BankTree {
        try CommitTree(commit, of: repository, on: branch)
    }

    public func branch(_ branch: String, of repository: String) throws -> any BankTree {
        try CommitTree(tipOf: branch, of: repository)
    }

    public func site(_ address: String) -> (any PublishedSite)? { LiveSite(address) }

    public func file(at path: String, limit: Int) throws -> Data {
        guard let bytes = try LocalFile.bytes(of: path, limit: limit) else { throw EdgeFailure("\(path): not there") }
        return bytes
    }

    public func write(_ bytes: Data, to path: String, replacing: Bool) throws {
        try LocalFile.write(bytes, to: path, replacing: replacing)
    }
}

/// What went wrong outside the tool, in words for the person who runs it.
public struct EdgeFailure: Error, Equatable, CustomStringConvertible {
    public let description: String

    init(_ description: String) { self.description = description }
}
