import BankSigning
import BankSigningPhone
import Foundation

/// The recovery key this app pins, the same as PrestoCV's own (ADR 0048, section 3).
///
/// There is none until the owner has made it (docs/maintainers/phrase-bank-recovery-key.md). The change that pins it
/// gives its generation and the 65 bytes of its public half, in base 64. Until then the app makes a key and shows it,
/// and imports and signs nothing.
enum PinnedRecoveryKey {
    static let generation = 1
    static let publicKey: String? = nil

    /// Nil when no key is pinned, or when what is pinned is no key: the app signs nothing in either case.
    static var pin: RecoveryPin? {
        guard let publicKey, let bytes = Data(base64Encoded: publicKey) else { return nil }
        do {
            return try RecoveryPin(generation: generation, publicKey: bytes, cryptography: CryptoKitCryptography())
        } catch {
            return nil
        }
    }
}
