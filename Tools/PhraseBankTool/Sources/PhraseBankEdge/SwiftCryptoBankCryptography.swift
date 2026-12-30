import Crypto
import Foundation
import PhraseBankUpdates

/// The tool's adapter of `BankCryptography`: ECDSA on P-256 with SHA-256, by swift-crypto, since Foundation on Linux
/// has neither (ADR 0048, section 8). It takes the same one form of each value as the app's adapter over CryptoKit: 65
/// bytes of an uncompressed X9.63 key, and 64 raw bytes of a signature. It verifies and hashes, and signs nothing.
public struct SwiftCryptoBankCryptography: BankCryptography {
    public init() {}

    public func isOnCurve(_ publicKey: Data) -> Bool { key(publicKey) != nil }

    public func isValid(signature: Data, of message: Data, by publicKey: Data) -> Bool {
        guard signature.count == 64, let key = key(publicKey) else { return false }
        do {
            return key.isValidSignature(try P256.Signing.ECDSASignature(rawRepresentation: signature), for: message)
        } catch {
            return false
        }
    }

    public func sha256(_ bytes: Data) -> Data { Data(SHA256.hash(data: bytes)) }

    /// The library refuses a point that is not on the curve.
    private func key(_ bytes: Data) -> P256.Signing.PublicKey? {
        guard bytes.count == 65, bytes.first == 0x04 else { return nil }
        do {
            return try P256.Signing.PublicKey(x963Representation: bytes)
        } catch {
            return nil
        }
    }
}
