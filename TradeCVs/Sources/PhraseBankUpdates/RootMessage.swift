import Foundation
import TradeCVs

// MARK: - What a root message says

/// The payload of a root message (ADR 0048, section 3), read or to be signed. A device takes a `RootMessage`.
public struct RootMessageContent: Sendable, Equatable {
    public enum Action: Sendable, Equatable {
        /// This key signs the manifests of the message's epoch.
        case key(BankKey)
        /// The signing key is used no more; of the bundled files, only these stay approved.
        case stop(approved: Set<BankHash>)
    }

    public let epoch: Int
    public let action: Action

    /// A message to be signed, held to every rule of the reading.
    public init(epoch: Int, action: Action, cryptography: some BankCryptography) throws(BankRefusal) {
        try self.init(payload: Self.payload(epoch: epoch, action: action), cryptography: cryptography)
    }

    /// Reads a payload that is written in the one form of `payload`; any other text is refused.
    public init(payload: String, cryptography: some BankCryptography) throws(BankRefusal) {
        // Bounds what is parsed.
        _ = try UnsignedBankMessage(payload, as: .rootMessage)
        try self.init(try StrictJSON.value(of: payload.utf8), cryptography: cryptography)
        guard self.payload.utf8.elementsEqual(payload.utf8) else { throw .syntax }
    }

    init(_ json: JSONValue, cryptography: some BankCryptography) throws(BankRefusal) {
        guard case .object(let members) = json else { throw .syntax }
        let fields: JSONFields
        switch members["action"] {
        case .string("key"):
            fields = try JSONFields(json, keys: ["format", "epoch", "action", "key"])
            action = .key(try Self.key(try fields.value("key"), cryptography))
        case .string("stop"):
            fields = try JSONFields(json, keys: ["format", "epoch", "action", "approved"])
            action = .stop(approved: try Self.approved(try fields.array("approved", atMost: BankLimits.entries)))
        default:
            throw .field("action")
        }
        _ = try fields.integer("format", in: 1...1)
        epoch = try fields.integer("epoch", in: BankLimits.numbers)
    }

    private static func key(_ json: JSONValue, _ cryptography: some BankCryptography) throws(BankRefusal) -> BankKey {
        let fields = try JSONFields(json, keys: ["id", "publicKey"])
        guard let bytes = Envelope.base64(try fields.string("publicKey")) else { throw .field("publicKey") }
        let key = try BankKey(publicKey: bytes, cryptography: cryptography)
        guard try fields.string("id") == key.id else { throw .field("id") }
        return key
    }

    private static func approved(_ elements: [JSONValue]) throws(BankRefusal) -> Set<BankHash> {
        var hashes: Set<BankHash> = []
        for element in elements {
            guard case .string(let text) = element, let hash = BankHash(text), hashes.insert(hash).inserted else {
                throw .field("approved")
            }
        }
        return hashes
    }

    /// The payload in its one written form: the keys in a fixed order, no space, and the hashes of a `stop` sorted.
    public var payload: String { Self.payload(epoch: epoch, action: action) }

    private static func payload(epoch: Int, action: Action) -> String {
        let members = switch action {
        case .key(let key):
            [
                "\"action\":\"key\"",
                "\"key\":" + BankJSON.object([
                    "\"id\":\"\(key.id)\"", "\"publicKey\":\"\(key.publicKey.base64EncodedString())\"",
                ]),
            ]
        case .stop(let approved):
            [
                "\"action\":\"stop\"",
                "\"approved\":" + BankJSON.array(approved.map(\.hex).sorted().map(BankJSON.string)),
            ]
        }
        return BankJSON.object(["\"format\":1", "\"epoch\":\(epoch)"] + members)
    }
}

// MARK: - Root messages

/// A message of the recovery key, the only one that can change the signing key or stop it (ADR 0048, section 3).
public struct RootMessage: Sendable, Equatable {
    public let content: RootMessageContent
    /// The envelope as it came, which the device keeps and verifies again at each load.
    public let envelope: Data

    public var epoch: Int { content.epoch }
    public var action: RootMessageContent.Action { content.action }

    /// The files a `stop` leaves approved; nil for a `key`.
    var approved: Set<BankHash>? {
        if case .stop(let approved) = action { approved } else { nil }
    }

    /// The message of an envelope signed by the recovery key, if it is of `epoch`, the one due.
    public init(
        verifying envelope: Data, by recoveryKey: BankKey, epoch due: Int, cryptography: some BankCryptography
    ) throws(BankRefusal) {
        try self.init(verifying: envelope, by: recoveryKey, cryptography: cryptography)
        guard epoch == due else { throw .epoch }
    }

    /// The message of an envelope signed by the recovery key, of whatever epoch: for a state kept on the device, whose
    /// messages are checked as a chain, and for the app that signs, which has no chain. What comes from the site goes
    /// through the reader above, with the epoch due.
    public init(
        verifying envelope: Data, by recoveryKey: BankKey, cryptography: some BankCryptography
    ) throws(BankRefusal) {
        let payload = try SignedPayload(
            verifying: envelope, as: .rootMessage, by: recoveryKey, cryptography: cryptography)
        content = try RootMessageContent(try payload.json(), cryptography: cryptography)
        self.envelope = envelope
    }
}
