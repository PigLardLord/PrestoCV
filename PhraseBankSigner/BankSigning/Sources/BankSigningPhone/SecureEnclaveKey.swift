#if canImport(LocalAuthentication)   // outbound adapter: platform code is allowed here (R11)
import BankSigning
import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// The adapter of `KeyCustody`: the only code of the repository that makes a signing key of the phrase bank or signs
/// with one (ADR 0048, section 3).
public struct SecureEnclaveKey: KeyCustody {
    public init() {}

    @concurrent
    public func makeKey() async throws -> MadeKey {
        let context = LAContext()
        defer { context.invalidate() }
        guard SecureEnclave.isAvailable,
              context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil),
              let access = SecAccessControlCreateWithFlags(
                  nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, [.privateKeyUsage, .biometryCurrentSet], nil)
        else { throw KeyCustodyFailure.faceNotAvailable }
        do {
            let key = try SecureEnclave.P256.Signing.PrivateKey(accessControl: access)
            return MadeKey(privateKey: key.dataRepresentation, publicKey: key.publicKey.x963Representation)
        } catch {
            throw Self.failure(error)
        }
    }

    @concurrent
    public func signature(of message: Data, by privateKey: Data, reason: String) async throws -> Data {
        // A context of its own for each payload, so that one face signs one.
        let context = LAContext()
        defer { context.invalidate() }
        context.localizedReason = reason
        do {
            let key = try SecureEnclave.P256.Signing.PrivateKey(
                dataRepresentation: privateKey, authenticationContext: context)
            // The Enclave asks for the face here, and signs only with it.
            return try key.signature(for: message).rawRepresentation
        } catch {
            throw Self.failure(error)
        }
    }

    private static func failure(_ error: any Error) -> KeyCustodyFailure {
        guard let code = (error as? LAError)?.code else { return .failed((error as NSError).code) }
        return switch code {
        case .userCancel, .appCancel, .systemCancel: .cancelled
        case .passcodeNotSet, .biometryNotAvailable, .biometryNotEnrolled, .biometryLockout: .faceNotAvailable
        default: .failed(code.rawValue)
        }
    }
}
#endif
