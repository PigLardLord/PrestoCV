import Foundation
import PhraseBankUpdates

// MARK: - The ports of the tool

/// The files of a folder or of a commit, by paths relative to it with `/` between their parts.
public protocol BankTree: Sendable {
    /// Every file under a folder at any depth, sorted; none when the folder is not there. Anything that is neither a
    /// file nor a folder, such as a link, throws.
    func paths(under folder: String) throws -> [String]
    /// A file, read up to `limit` plus one byte; nil when it is not there.
    func bytes(of path: String, limit: Int) throws -> Data?
}

/// The live site, an untrusted channel.
public protocol PublishedSite: Sendable {
    /// The answer to a path, read up to `limit` plus one byte; nil when the site says that it has none. Any other
    /// answer throws.
    func answer(to path: String, limit: Int) async throws -> Data?
}

/// All that the tool reaches outside its own memory. No port signs: a signature comes in as a file.
public protocol PublishingEdge: Sendable {
    var cryptography: any BankCryptography { get }
    func folder(_ path: String) -> any BankTree
    /// The files of a commit, given by its 40 digits, of the clone at `repository`. Throws unless `branch` holds it.
    func commit(_ commit: String, of repository: String, on branch: String) throws -> any BankTree
    /// The files at the tip of a branch, given by its full name, of the clone at `repository`.
    func branch(_ branch: String, of repository: String) throws -> any BankTree
    /// Nil when the address is not one the monitor may read.
    func site(_ address: String) -> (any PublishedSite)?
    /// A file given on the command line, read up to `limit` plus one byte.
    func file(at path: String, limit: Int) throws -> Data
    /// Writes a file whole, making its folders. Unless `replacing`, a file that is there with other bytes throws.
    func write(_ bytes: Data, to path: String, replacing: Bool) throws
}
