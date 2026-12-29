#if canImport(CryptoKit)
import BankSigningPhone
import CryptoKit
import Foundation
import Testing

/// The cryptography of the phone, with a key made in the memory of the test. The Secure Enclave needs the owner's
/// phone.
@Suite("Signing app - CryptoKit")
struct CryptoKitCryptographyTests {
    private let cryptography = CryptoKitCryptography()
    private let key = P256.Signing.PrivateKey()

    @Test("A signature passes only over its message, whole, by its key")
    func signatures() throws {
        let message = Data("PrestoCV".utf8), publicKey = key.publicKey.x963Representation
        let made = try key.signature(for: message)
        let signature = made.rawRepresentation, other = P256.Signing.PrivateKey().publicKey.x963Representation
        #expect(cryptography.isValid(signature: signature, of: message, by: publicKey))
        #expect(!cryptography.isValid(signature: signature, of: message + Data([0]), by: publicKey))
        #expect(!cryptography.isValid(signature: signature, of: message, by: other))
        #expect(!cryptography.isValid(signature: Data(signature.dropLast()), of: message, by: publicKey))
        #expect(!cryptography.isValid(signature: made.derRepresentation, of: message, by: publicKey))
    }

    @Test("A public key is a point of the curve in its one form")
    func keys() {
        let whole = key.publicKey.x963Representation
        #expect(cryptography.isOnCurve(whole))
        #expect(!cryptography.isOnCurve(key.publicKey.compressedRepresentation))
        #expect(!cryptography.isOnCurve(Data([0x04]) + Data(repeating: 1, count: 64)))
        #expect(!cryptography.isOnCurve(Data()))
    }

    @Test("SHA-256 gives the published hash of abc")
    func hash() {
        let hex = cryptography.sha256(Data("abc".utf8)).map { String($0, radix: 16) }
        #expect(hex.prefix(4) == ["ba", "78", "16", "bf"])
        #expect(hex.count == 32)
    }
}
#endif
