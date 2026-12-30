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
}

/// The signed list of every file of the bank (ADR 0048, section 2).
struct BankManifest: Sendable, Equatable {
    let epoch: Int
    let version: Int
    let files: [BankEntry]
    /// The SHA-256 of the signed bytes: the manifest's identity.
    let fingerprint: BankHash
    /// The envelope as it came, which the device keeps and verifies again at each load.
    let envelope: Data

    /// The manifest of an envelope signed by `key`.
    init(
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
        let fields = try JSONFields(
            try payload.json(), keys: ["format", "epoch", "version", "previous", "source", "files"])
        _ = try fields.integer("format", in: 1...1)
        epoch = try fields.integer("epoch", in: BankLimits.numbers)
        version = try fields.integer("version", in: BankLimits.numbers)
        // The device keeps neither: a newer manifest replaces any it missed, and the source is for who checks one.
        if version == 1 {
            guard try fields.value("previous") == .null else { throw .field("previous") }
        } else {
            _ = try fields.hash("previous")
        }
        _ = try fields.string("source", where: { BankHash.isHex($0, digits: 40) })
        var files: [BankEntry] = []
        for file in try fields.array("files", atMost: BankLimits.entries) {
            files.append(try BankEntry(file, fileLimit: fileLimit))
        }
        try Self.check(files)
        self.files = files
        fingerprint = BankHash(of: payload.signedBytes, by: cryptography)
        self.envelope = envelope
    }

    /// The rules between entries: no hash twice, and the entries of a market and part newest first.
    private static func check(_ files: [BankEntry]) throws(BankRefusal) {
        var hashes: Set<BankHash> = []
        var revisions: [String: Int] = [:]
        for file in files {
            guard hashes.insert(file.hash).inserted else { throw .field("sha256") }
            let newer = revisions.updateValue(file.revision, forKey: file.market + "/" + file.part)
            guard newer.map({ $0 > file.revision }) ?? true else { throw .field("revision") }
        }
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

    /// `^[a-z0-9-]{1,32}$`
    private static func isPart(_ text: String) -> Bool {
        (1...32).contains(text.utf8.count) && text.utf8.allSatisfy {
            (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) || $0 == 0x2D
        }
    }
}
