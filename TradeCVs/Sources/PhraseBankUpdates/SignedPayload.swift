import Foundation

// MARK: - The envelope

/// The payload of an envelope, with the bytes its signature covers. A payload is parsed only once one of the two ways
/// below made it, so unsigned text never reaches the parser of the payloads.
struct SignedPayload {
    /// The kind's name, a line feed and the payload's UTF-8 bytes.
    let signedBytes: Data
    private let payload: String

    /// Checks an envelope's size, its form and its signature by `key`, in this order. The key id in the envelope is
    /// only a label, not signed: its form is checked, and what it says is read nowhere.
    init(
        verifying envelope: Data, as kind: BankMessageKind, by key: BankKey, cryptography: some BankCryptography
    ) throws(BankRefusal) {
        let read = try Envelope(envelope, limit: kind.limit)
        self.init(read, kind)
        guard cryptography.isValid(signature: read.signature, of: signedBytes, by: key.publicKey) else {
            throw .signature
        }
    }

    /// The payload of the manifest inside the app, which Apple signed with it: the release's check verified its
    /// signature, and the device reads it without checking it again (ADR 0048, section 4).
    init(bundled envelope: Data) throws(BankRefusal) {
        self.init(try Envelope(envelope, limit: BankMessageKind.manifest.limit), .manifest)
    }

    private init(_ envelope: Envelope, _ kind: BankMessageKind) {
        payload = envelope.payload
        signedBytes = kind.signedBytes(of: envelope.payload)
    }

    func json() throws(BankRefusal) -> JSONValue {
        try StrictJSON.value(of: payload.utf8)
    }
}

/// What an envelope holds, not verified. Its key id is checked for its form and not kept: nothing signs it.
struct Envelope {
    let payload: String
    let signature: Data

    init(_ bytes: Data, limit: Int) throws(BankRefusal) {
        guard bytes.count <= limit else { throw .tooLarge }
        let fields = try JSONFields(try StrictJSON.value(of: bytes), keys: ["payload", "key", "signature"])
        payload = try fields.string("payload")
        _ = try fields.string("key", where: { BankHash.isHex($0, digits: 16) })
        guard let signature = Self.base64(try fields.string("signature")), signature.count == 64 else {
            throw .field("signature")
        }
        self.signature = signature
    }

    /// The bytes of a base64 text written in its one canonical way.
    static func base64(_ text: String) -> Data? {
        guard let bytes = Data(base64Encoded: text), bytes.base64EncodedString() == text else { return nil }
        return bytes
    }
}
