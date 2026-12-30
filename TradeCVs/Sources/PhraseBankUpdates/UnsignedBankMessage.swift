import Foundation
import TradeCVs

// MARK: - A message before its signature

/// The two signed messages (ADR 0048, section 2), by the first line of the bytes their signature covers.
public enum BankMessageKind: String, Sendable {
    case manifest = "PrestoCV phrase bank v1"
    case rootMessage = "PrestoCV phrase bank root v1"

    /// The most bytes of the envelope.
    public var limit: Int {
        switch self {
        case .manifest: BankLimits.manifest
        case .rootMessage: BankLimits.rootMessage
        }
    }

    /// The kind's name, a line feed and the payload's UTF-8 bytes.
    func signedBytes(of payload: String) -> Data { Data((rawValue + "\n" + payload).utf8) }
}

/// A payload to sign, and the envelope that a signature of it makes. The app that signs takes its bytes from here, and
/// the tool that publishes its envelopes: neither writes a form of its own. Nothing here signs.
public struct UnsignedBankMessage: Sendable, Equatable {
    public let kind: BankMessageKind
    public let payload: String

    /// Refuses a payload whose envelope would be over the kind's limit, before anybody signs it.
    public init(_ payload: String, as kind: BankMessageKind) throws(BankRefusal) {
        self.payload = payload
        self.kind = kind
        guard envelopeSize <= kind.limit else { throw .tooLarge }
    }

    /// The bytes its envelope has, whoever signs it: a key's id and a signature are of one length.
    public var envelopeSize: Int {
        envelope(keyID: String(repeating: "0", count: 16), signature: Data(count: 64)).count
    }

    /// What a key signs.
    public var signedBytes: Data { kind.signedBytes(of: payload) }

    /// The message's identity, which a person compares.
    public func fingerprint(by cryptography: some BankCryptography) -> BankHash {
        BankHash(of: signedBytes, by: cryptography)
    }

    /// The envelope of a signature, 64 raw bytes, that `key` made of this payload. Any other is refused.
    public func envelope(
        signature: Data, by key: BankKey, cryptography: some BankCryptography
    ) throws(BankRefusal) -> Data {
        guard signature.count == 64, cryptography.isValid(signature: signature, of: signedBytes, by: key.publicKey)
        else { throw .signature }
        return envelope(keyID: key.id, signature: signature)
    }

    private func envelope(keyID: String, signature: Data) -> Data {
        Data(BankJSON.object([
            "\"payload\":\(BankJSON.string(payload))", "\"key\":\"\(keyID)\"",
            "\"signature\":\"\(signature.base64EncodedString())\"",
        ]).utf8)
    }
}
