#if canImport(CryptoKit)   // outbound adapter: platform code is allowed here (R11)
import CryptoKit
import Foundation
import PhraseBankUpdates

/// The adapter of `BankCryptography`: ECDSA on P-256 with SHA-256, by CryptoKit (ADR 0048, section 2).
///
/// It takes one form of each value, whatever else the library would read: 65 bytes of an uncompressed X9.63 key, and
/// 64 raw bytes of a signature. What is not of that form, or is no point of the curve, is false and never an error.
public struct CryptoKitBankCryptography: BankCryptography {
    public init() {}

    public func isOnCurve(_ publicKey: Data) -> Bool {
        key(publicKey) != nil
    }

    public func isValid(signature: Data, of message: Data, by publicKey: Data) -> Bool {
        guard signature.count == 64, let key = key(publicKey) else { return false }
        do {
            return key.isValidSignature(try P256.Signing.ECDSASignature(rawRepresentation: signature), for: message)
        } catch {
            return false
        }
    }

    public func sha256(_ bytes: Data) -> Data {
        Data(SHA256.hash(data: bytes))
    }

    /// CryptoKit refuses a point that is not on the curve.
    private func key(_ bytes: Data) -> P256.Signing.PublicKey? {
        guard bytes.count == 65, bytes.first == 0x04 else { return nil }
        do {
            return try P256.Signing.PublicKey(x963Representation: bytes)
        } catch {
            return nil
        }
    }
}
#endif
