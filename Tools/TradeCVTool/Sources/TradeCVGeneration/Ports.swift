import Foundation

// MARK: - The edge of a run

/// What the provider answered a request: the HTTP status and the body.
public struct HTTPReply: Sendable, Equatable {
    public let status: Int
    public let body: Data

    public init(status: Int, body: Data) {
        self.status = status
        self.body = body
    }
}

/// A request that got no HTTP answer: the connection failed or timed out.
public struct TransportFailure: Error, Equatable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}

/// The provider of the model, behind the edge: one request body sent to the endpoint with the key, one answer back. The
/// adapter puts the key in the authorization header only.
public protocol ModelPort: Sendable {
    func send(_ body: Data, to endpoint: URL, key: APIKey) async throws(TransportFailure) -> HTTPReply
}

/// The files of a run, behind the edge.
public protocol FileSystem: Sendable {
    /// The bytes of a file the run reads: the inputs, the config, the secrets bundle, a norm list.
    func read(_ path: String) throws -> Data
    /// Whether there is a file at the path.
    func exists(_ path: String) -> Bool
    /// Makes the file's folder and the file when there are none, and checks that it opens for append.
    func prepareAppend(_ path: String) throws
    /// Adds the bytes at the end of the file, which it creates when there is none: a line of the ledger. Two writers
    /// never overwrite each other's line.
    func append(_ data: Data, to path: String) throws
    /// Holds an exclusive lock on the file, which it creates when there is none, from reading its whole contents
    /// through adding the line `decide` returns (nothing when it returns nil), so that two runs on one ledger never
    /// both read the same sum and book against it. `decide` gets the whole contents.
    func appendDeciding(to path: String, _ decide: (Data) throws -> Data?) throws
    /// Writes the file whole, creating its folder, over a file that is there: a CV written with `--replace`, or a reply
    /// set aside with its faults.
    func write(_ data: Data, to path: String) throws
    /// Makes the file with these bytes and its folder, in one step that fails with `FileExists` when something is
    /// already at the path, so that a file that appears meanwhile is never written over.
    func create(_ data: Data, at path: String) throws
}

/// A file is already where `FileSystem.create` was to make one.
public struct FileExists: Error, Equatable {
    public let path: String

    public init(path: String) {
        self.path = path
    }
}

/// Why a file of the run or a value in it is refused. The message never holds a secret.
public struct GenerationError: Error, Equatable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}
