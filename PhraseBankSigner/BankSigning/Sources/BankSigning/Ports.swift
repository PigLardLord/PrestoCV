import Foundation
import PhraseBankUpdates

// MARK: - The key

/// A signing key just made (ADR 0048, section 3).
public struct MadeKey: Sendable, Equatable {
    /// What this phone's Secure Enclave wrapped. It is of use to no other device.
    public let privateKey: Data
    /// The public half: 65 bytes in X9.63 form.
    public let publicKey: Data

    public init(privateKey: Data, publicKey: Data) {
        self.privateKey = privateKey
        self.publicKey = publicKey
    }
}

/// Why the phone made no key or no signature.
public enum KeyCustodyFailure: Error, Sendable, Equatable {
    /// The owner, or the system, closed the face check.
    case cancelled
    /// The phone has no Secure Enclave, no passcode or no enrolled face, or Face ID is locked.
    case faceNotAvailable
    /// What the phone gave is no key, or a signature that the key does not verify.
    case notUsable
    /// Any other error, with its code. A key ends this way when the faces enrolled on the phone change.
    case failed(Int)
}

/// The Secure Enclave with the face check in front of it.
///
/// The approval is no port of its own: the Enclave itself refuses to sign without a face, and a "yes" that came apart
/// from the signature could be used for another. So, for the adapter:
///
/// - each `signature` asks for the face anew, with a context of its own that ends with the call;
/// - a key takes only the faces enrolled when it was made, never the passcode, and never leaves the phone.
public protocol KeyCustody: Sendable {
    /// Makes a key. It replaces nothing: the one in use ends when the record that holds it is written over.
    func makeKey() async throws -> MadeKey
    /// The signature of `message`, 64 raw bytes (r, s), by the key that `privateKey` wraps.
    /// - Parameter reason: what the face check says it is for.
    func signature(of message: Data, by privateKey: Data, reason: String) async throws -> Data
}

// MARK: - What the phone keeps

/// The one keychain item that holds the key's record. It is there only while the phone has a passcode, stays on this
/// phone, and is never synchronised.
public protocol KeyRecordItem: Sendable {
    /// Nil when there is none. An item that is there and cannot be read now throws.
    func load() async throws -> Data?
    /// Puts the bytes in place of what is there, in one operation: a write that fails leaves the item as it was.
    func save(_ bytes: Data) async throws
}

/// The files of the last signed set on the disk, each under a hash. The desk checks every byte it reads.
public protocol SignedFiles: Sendable {
    /// A file, read up to `limit` plus one byte; nil when it is not there.
    func bytes(of name: BankHash, limit: Int) async throws -> Data?
    /// Writes a file whole and on the disk before it returns.
    func write(_ bytes: Data, as name: BankHash) async throws
    /// Removes every other file.
    func removeAll(but names: Set<BankHash>) async throws
}

// MARK: - What comes in and goes out

/// A file that the owner chose, untrusted.
public protocol IncomingFiles: Sendable {
    /// Its bytes, read up to `limit` plus one.
    func bytes(of file: URL, limit: Int) async throws -> Data
}

/// Files for the owner to send with the system's share sheet. None is secret.
public protocol OutgoingFiles: Sendable {
    /// Puts the bytes in a file of this name, in place of what an earlier call left there.
    func place(_ bytes: Data, named name: String) async throws -> URL
}

/// The draw of a sample. Nobody who prepares a publication may foresee it.
public protocol SampleDraw: Sendable {
    /// The numbers from 0 to `count` less one, each once, in an order drawn at random.
    func order(of count: Int) -> [Int]
}
