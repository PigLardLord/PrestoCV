import Foundation

// MARK: - Root messages

/// A message of the recovery key, the only one that can change the signing key or stop it (ADR 0048, section 3).
struct RootMessage: Sendable, Equatable {
    enum Action: Sendable, Equatable {
        /// This key signs the manifests of the message's epoch.
        case key(BankKey)
        /// The signing key is used no more; of the bundled files, only these stay approved.
        case stop(approved: Set<BankHash>)
    }

    let epoch: Int
    let action: Action
    /// The envelope as it came, which the device keeps and verifies again at each load.
    let envelope: Data

    /// The files a `stop` leaves approved; nil for a `key`.
    var approved: Set<BankHash>? {
        if case .stop(let approved) = action { approved } else { nil }
    }

    /// The message of an envelope signed by the recovery key, if it is of `epoch`, the one due.
    init(
        verifying envelope: Data, by recoveryKey: BankKey, epoch due: Int, cryptography: some BankCryptography
    ) throws(BankRefusal) {
        try self.init(verifying: envelope, by: recoveryKey, cryptography: cryptography)
        guard epoch == due else { throw .epoch }
    }

    /// The message of an envelope signed by the recovery key, of whatever epoch.
    init(verifying envelope: Data, by recoveryKey: BankKey, cryptography: some BankCryptography) throws(BankRefusal) {
        let payload = try SignedPayload(
            verifying: envelope, as: .rootMessage, by: recoveryKey, cryptography: cryptography)
        let json = try payload.json()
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
        self.envelope = envelope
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
}
