import Foundation

// MARK: - Limits

/// The limits of ADR 0048, section 2, checked before anything is parsed.
public enum BankLimits {
    /// The bytes of a manifest's envelope.
    public static let manifest = 320 * 1_024
    /// The bytes of a root message's envelope.
    public static let rootMessage = 96 * 1_024
    /// The bytes of the root messages a device reads and keeps for a generation.
    public static let chain = 8 * 1_024 * 1_024
    /// The bytes of a file of the bank.
    public static let file = 1_024 * 1_024
    /// The bytes of a signing file, which only the app that signs reads: three revisions of the two parts of seven
    /// markets at the most a file may have, in base64.
    public static let signingFile = 64 * 1_024 * 1_024
    /// The entries of a manifest, and the hashes of a `stop`.
    public static let entries = 1_000
    /// Versions, epochs, revisions and schemas: the whole numbers that JSON carries exactly.
    static let numbers = 1...9_007_199_254_740_991
}

// MARK: - Refusals

/// Why a signed message or a manifest is refused, whole: a code for the log, never a text of the message.
public enum BankRefusal: Error, Sendable, Equatable {
    /// It is over its limit, and was not parsed.
    case tooLarge
    /// It would take the root messages of the generation over their limit.
    case chainTooLong
    /// It is not the JSON the formats are written in.
    case syntax
    /// An object has a key its format does not name.
    case unknownKey
    /// An object has a key twice.
    case repeatedKey
    /// The field of this key, one of the format's own, is missing or breaks its rule.
    case field(String)
    /// The key that has to sign it did not.
    case signature
    /// It is of another epoch than the one due.
    case epoch
    /// It is below the floor, or at it and not the manifest the floor names.
    case belowFloor
    /// A state kept on the device says it is of a later generation of the recovery key than this version knows.
    case generation
    /// A state kept on the device ends with a key and has no manifest of its epoch, or with a stop and has one.
    case incomplete
}

// MARK: - Hashes and keys

/// A SHA-256, in 64 lowercase hexadecimal digits.
public struct BankHash: Sendable, Hashable {
    public let hex: String

    /// Nil when `hex` is anything but 64 lowercase hexadecimal digits.
    public init?(_ hex: String) {
        guard Self.isHex(hex, digits: 64) else { return nil }
        self.hex = hex
    }

    /// The digits in groups of four, as a person compares them.
    public var grouped: String {
        let digits = Array(hex)
        return stride(from: 0, to: digits.count, by: 4).map { String(digits[$0..<($0 + 4)]) }.joined(separator: " ")
    }

    public init(of bytes: Data, by cryptography: some BankCryptography) {
        let digits = Array("0123456789abcdef")
        hex = String(cryptography.sha256(bytes).flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 15)]] })
    }

    static func isHex(_ text: String, digits: Int) -> Bool {
        text.utf8.count == digits && text.utf8.allSatisfy { (0x30...0x39).contains($0) || (0x61...0x66).contains($0) }
    }
}

/// A P-256 public key on the curve.
public struct BankKey: Sendable, Equatable {
    /// The key in X9.63 form: `04`, then x and y.
    public let publicKey: Data
    /// The SHA-256 of `publicKey`, which a person compares.
    public let fingerprint: BankHash
    /// The first 16 digits of the fingerprint. It labels an envelope and proves nothing.
    public var id: String { String(fingerprint.hex.prefix(16)) }

    public init(publicKey: Data, cryptography: some BankCryptography) throws(BankRefusal) {
        guard publicKey.count == 65, publicKey.first == 0x04, cryptography.isOnCurve(publicKey) else {
            throw .field("publicKey")
        }
        self.publicKey = publicKey
        fingerprint = BankHash(of: publicKey, by: cryptography)
    }
}

/// What a release pins (ADR 0048, section 3). None of it is secret.
public struct BankPins: Sendable, Equatable {
    /// The generation of the recovery key, counted from 1.
    public let generation: Int
    /// The paper key, which signs only root messages.
    public let recoveryKey: BankKey
    /// The epoch of the release's newest root message, a `key`.
    public let epoch: Int
    /// The key that signs the manifests of that epoch.
    public let signingKey: BankKey

    public init(generation: Int, recoveryKey: BankKey, epoch: Int, signingKey: BankKey) {
        self.generation = generation
        self.recoveryKey = recoveryKey
        self.epoch = epoch
        self.signingKey = signingKey
    }
}

// MARK: - The floor

/// A place in the history of the bank: an epoch, a version in it, and the manifest there. A device's floor is the
/// highest it accepted, and alone keeps it from going back.
public struct BankFloor: Sendable, Equatable {
    public let epoch: Int
    /// 0 for an epoch with no manifest, that of a `stop`.
    public let version: Int
    /// The fingerprint of the manifest; nil exactly at version 0.
    public let fingerprint: BankHash?

    /// Nil when the numbers are out of range, or a version has no fingerprint or version 0 has one.
    public init?(epoch: Int, version: Int, fingerprint: BankHash?) {
        guard BankLimits.numbers.contains(epoch), version == 0 || BankLimits.numbers.contains(version),
              (version == 0) == (fingerprint == nil)
        else { return nil }
        self.epoch = epoch
        self.version = version
        self.fingerprint = fingerprint
    }

    init(of manifest: BankManifest) {
        epoch = manifest.epoch
        version = manifest.version
        fingerprint = manifest.fingerprint
    }

    init(ofStop message: RootMessage) {
        epoch = message.epoch
        version = 0
        fingerprint = nil
    }

    func isBelow(_ other: BankFloor) -> Bool {
        (epoch, version) < (other.epoch, other.version)
    }

    /// Whether a device at this floor may take what stands at `place`: something above it, or the very same.
    func admits(_ place: BankFloor) -> Bool {
        isBelow(place) || self == place
    }
}
