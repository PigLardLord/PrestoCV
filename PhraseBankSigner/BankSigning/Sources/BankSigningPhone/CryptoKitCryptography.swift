#if canImport(CryptoKit)   // outbound adapter: platform code is allowed here (R11)
import CryptoKit
import Foundation
import PhraseBankUpdates

/// The adapter of `BankCryptography`, over CryptoKit. PrestoCV's own is in the target of the site, with the code that
/// makes its requests: this app links no such code, so it has one of its own. It takes the same one form of each value.
public struct CryptoKitCryptography: BankCryptography {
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
