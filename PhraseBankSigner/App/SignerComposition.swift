import BankSigning
import BankSigningPhone
import BankSigningPresentation
import Foundation

/// The only composition of the app (R4): the desk over the phone's own keychain, Secure Enclave and folders, and the
/// view models over the one desk.
@MainActor
final class SignerComposition {
    let key: KeyViewModel
    let publication: PublicationViewModel

    init() {
        let desk = SigningDesk(
            recovery: PinnedRecoveryKey.pin, cryptography: CryptoKitCryptography(), custody: SecureEnclaveKey(),
            // The name of the item in the keychain: another name would lose the key.
            item: KeychainKeyRecord(service: "com.PigLardLord.prestocv.phrasebanksigner.key"),
            files: SignedFileFolder(URL.applicationSupportDirectory.appending(path: "SignedSet")), draw: SystemDraw())
        let incoming = PickedFiles()
        let outgoing = OutgoingFolder(URL.temporaryDirectory.appending(path: "Outgoing"))
        key = KeyViewModel(desk: desk, incomingFiles: incoming, outgoingFiles: outgoing)
        publication = PublicationViewModel(desk: desk, incomingFiles: incoming, outgoingFiles: outgoing)
    }
}
