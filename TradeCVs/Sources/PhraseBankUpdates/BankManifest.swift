import Foundation
import TradeCVs

// MARK: - The manifest

/// One file a manifest names. Its market, part and schema may be ones this version does not know: such an entry is
/// valid, and no market and part of this version ever asks for it.
public struct BankEntry: Sendable, Equatable {
    public let market: String
    public let part: String
    public let revision: Int
    public let schema: Int
    public let hash: BankHash
    public let bytes: Int

    /// Checks nothing: the list that takes the entry does.
    public init(market: String, part: String, revision: Int, schema: Int, hash: BankHash, bytes: Int) {
        self.market = market
        self.part = part
        self.revision = revision
        self.schema = schema
        self.hash = hash
        self.bytes = bytes
    }
}

/// The signed list of every file of the bank (ADR 0048, section 2).
public struct BankManifest: Sendable, Equatable {
    public let content: BankManifestContent
    /// The SHA-256 of the signed bytes: the manifest's identity.
    public let fingerprint: BankHash
    /// The envelope as it came, which the device keeps and verifies again at each load.
    public let envelope: Data

    public var epoch: Int { content.epoch }
    public var version: Int { content.version }
    public var files: [BankEntry] { content.files }

    /// The manifest of an envelope signed by `key`.
    public init(
        verifying envelope: Data, by key: BankKey, fileLimit: Int, cryptography: some BankCryptography
    ) throws(BankRefusal) {
        let payload = try SignedPayload(verifying: envelope, as: .manifest, by: key, cryptography: cryptography)
        try self.init(payload, envelope: envelope, fileLimit: fileLimit, cryptography: cryptography)
    }

    /// The manifest inside the app, read as strictly.
    init(bundled envelope: Data, fileLimit: Int, cryptography: some BankCryptography) throws(BankRefusal) {
        try self.init(
            try SignedPayload(bundled: envelope), envelope: envelope, fileLimit: fileLimit, cryptography: cryptography)
    }

    private init(
        _ payload: SignedPayload, envelope: Data, fileLimit: Int, cryptography: some BankCryptography
    ) throws(BankRefusal) {
        content = try BankManifestContent(try payload.json(), fileLimit: fileLimit)
        fingerprint = BankHash(of: payload.signedBytes, by: cryptography)
        self.envelope = envelope
    }
}

extension BankEntry {
    init(_ json: JSONValue, fileLimit: Int) throws(BankRefusal) {
        let fields = try JSONFields(json, keys: ["market", "part", "revision", "schema", "sha256", "bytes"])
        market = try fields.string("market", where: Self.isMarket)
        part = try fields.string("part", where: Self.isPart)
        revision = try fields.integer("revision", in: BankLimits.numbers)
        schema = try fields.integer("schema", in: BankLimits.numbers)
        hash = try fields.hash("sha256")
        bytes = try fields.integer("bytes", in: 1...fileLimit)
    }

    /// `^[a-z]{2}-[A-Z]{2}$`
    private static func isMarket(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        let lowercase: ClosedRange<UInt8> = 0x61...0x7A, uppercase: ClosedRange<UInt8> = 0x41...0x5A
        return bytes.count == 5 && bytes[2] == 0x2D && bytes[..<2].allSatisfy(lowercase.contains)
            && bytes[3...].allSatisfy(uppercase.contains)
    }

    /// Whether a text is the `place` of an entry.
    static func isPlace(_ text: String) -> Bool {
        let pieces = text.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        return pieces.count == 2 && isMarket(pieces[0]) && isPart(pieces[1])
    }

    /// `^[a-z0-9-]{1,32}$`
    private static func isPart(_ text: String) -> Bool {
        (1...32).contains(text.utf8.count) && text.utf8.allSatisfy {
            (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) || $0 == 0x2D
        }
    }
}
