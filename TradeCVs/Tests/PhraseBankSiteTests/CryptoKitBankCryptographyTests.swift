#if canImport(CryptoKit)
import CryptoKit
import Foundation
import PhraseBankSite
@testable import PhraseBankUpdates
import Testing

/// The real signatures. Every private key lives in the memory of a test, and the one of the fixed vector was never kept.
@Suite("Phrase bank site - signatures and hashes")
struct CryptoKitBankCryptographyTests {
    private let cryptography = CryptoKitBankCryptography()
    private let message = Data("PrestoCV phrase bank v1\n{}".utf8)

    @Test("A signature is good for its own message and key alone")
    func signatures() throws {
        let key = P256.Signing.PrivateKey(), other = P256.Signing.PrivateKey()
        let publicKey = key.publicKey.x963Representation
        let signature = try key.signature(for: message).rawRepresentation
        #expect(cryptography.isValid(signature: signature, of: message, by: publicKey))
        #expect(!cryptography.isValid(signature: signature, of: message + Data([0]), by: publicKey))
        #expect(!cryptography.isValid(signature: signature, of: message, by: other.publicKey.x963Representation))
        for index in [0, 31, 32, 63] {
            var altered = signature
            altered[index] ^= 1
            #expect(!cryptography.isValid(signature: altered, of: message, by: publicKey))
        }
    }

    @Test("Only 64 raw bytes are a signature")
    func signatureForms() throws {
        let key = P256.Signing.PrivateKey(), signature = try key.signature(for: message)
        let publicKey = key.publicKey.x963Representation, raw = signature.rawRepresentation
        for form in [signature.derRepresentation, Data(), raw.dropLast(), raw + Data([0]), Data(count: 64)] {
            #expect(!cryptography.isValid(signature: Data(form), of: message, by: publicKey))
        }
    }

    @Test("Only 65 bytes that start with 04 and are a point of the curve are a key")
    func keys() throws {
        let key = P256.Signing.PrivateKey(), whole = key.publicKey.x963Representation
        let signature = try key.signature(for: message).rawRepresentation
        #expect(cryptography.isOnCurve(whole))
        var offCurve = whole, hybrid = whole
        offCurve[64] ^= 1
        hybrid[0] = 0x06 | (whole[64] & 1)
        let forms = [
            offCurve, hybrid, Data([0x04]) + Data(count: 64), key.publicKey.compressedRepresentation,
            key.publicKey.rawRepresentation, key.publicKey.derRepresentation, whole + Data([0]), Data([0]), Data(),
        ]
        for form in forms {
            #expect(!cryptography.isOnCurve(form))
            #expect(!cryptography.isValid(signature: signature, of: message, by: form))
        }
    }

    @Test("A slice of a larger answer is read as the same bytes")
    func slices() throws {
        let key = P256.Signing.PrivateKey(), publicKey = key.publicKey.x963Representation
        let signature = try key.signature(for: message).rawRepresentation
        #expect(cryptography.isValid(
            signature: (Data([1, 2, 3]) + signature).dropFirst(3), of: (Data([9]) + message).dropFirst(),
            by: (Data([4, 4]) + publicKey).dropFirst(2)))
    }

    @Test("SHA-256 gives its 32 bytes")
    func hash() {
        let empty = "47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU=", abc = "ungWv48Bz+pBQUDeXa4iI7ADYaOWF3qctBD/YfIAFa0="
        #expect(cryptography.sha256(Data()).base64EncodedString() == empty)
        #expect(cryptography.sha256(Data("abc".utf8)).base64EncodedString() == abc)
    }

    @Test("A root message signed by OpenSSL is read whole, and with one byte changed is refused")
    func openSSL() throws {
        // Made once with `openssl dgst -sha256 -sign`, whose signature was then written as raw r and s.
        let publicKey = try #require(Data(base64Encoded:
            "BJVr1sLklPwttFhoJB5A0zxOEEHaAFeJHMmTH06zs5fDfhgFPtukZ+8hQgDZ08Pgwqd9UIPff48QUJUXsF1M35s="))
        let signature =
            "HFCwBy3TQ2QzzYzXe69YY+H4lKIs6k5X2poJ0w9ELxfujIlZZa1ZqY1tBfnGVdOvveJkiru9bTQm8RlZoSLSRA=="
        let approved = String(repeating: "0", count: 63) + "1"
        let payload = #"{\"format\":1,\"epoch\":2,\"action\":\"stop\",\"approved\":[\"\#(approved)\"]}"#
        let recovery = try BankKey(publicKey: publicKey, cryptography: cryptography)
        #expect(recovery.id == "f7e75710692faa97")
        let envelope = #"{"payload":"\#(payload)","key":"\#(recovery.id)","signature":"\#(signature)"}"#
        let read = try RootMessage(
            verifying: Data(envelope.utf8), by: recovery, epoch: 2, cryptography: cryptography)
        #expect(read.approved == [try #require(BankHash(approved))])
        let changed = envelope.replacingOccurrences(of: #"\"epoch\":2"#, with: #"\"epoch\":3"#)
        #expect(changed != envelope)
        #expect(throws: BankRefusal.signature) {
            try RootMessage(verifying: Data(changed.utf8), by: recovery, epoch: 3, cryptography: cryptography)
        }
    }
}
#endif
