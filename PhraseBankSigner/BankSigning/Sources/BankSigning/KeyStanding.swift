import Foundation
import PhraseBankUpdates
import TradeCVs

// MARK: - What the key may do

/// How the phone's key stands. It is worked out at each call from what the phone keeps, and is stored nowhere.
public enum KeyStanding: Sendable, Equatable {
    /// There is no key, or it went with the passcode or the phone.
    case none
    /// What the keychain holds is no record of this app: the key is lost.
    case damaged
    /// The key signs nothing until the root message that names it is imported (section 3, row 1).
    case waiting(BankKey)
    /// The key signs the manifests of `epoch`, the next one after `last`; nil before its first.
    case ready(BankKey, epoch: Int, last: SignedSet?)
    /// The key signs nothing.
    case blocked(BankKey, KeyBlock)

    /// Nil when there is no usable record of one.
    public var key: BankKey? {
        switch self {
        case .none, .damaged: nil
        case .waiting(let key), .ready(let key, _, _), .blocked(let key, _): key
        }
    }
}

/// Why a key that was named signs nothing.
public enum KeyBlock: Sendable, Equatable {
    /// This build pins no recovery key. A build that pins it brings the key back.
    case noRecoveryKey
    /// This build pins another recovery key than the one that named the key (row 8): a new key is due, or the build is
    /// the wrong one.
    case otherRecoveryKey
    /// The root message of this epoch stopped it, or named another key (rows 3 and 4): a new key is due.
    case ended(epoch: Int)
    /// The last signed set is missing or is not what the key signed (row 5): with nothing to compare with, a new key is
    /// due.
    case signedSetLost
}

/// What the key signed last: the ground every later publication is compared with.
public struct SignedSet: Sendable, Equatable {
    public let manifest: BankManifest
    /// The 64 raw bytes, to be sent again when the first sending was lost.
    public let signature: Data
    /// Every file the manifest names, by its hash.
    public let files: [BankHash: PhraseBankFile]
    /// The highest revisions of every manifest the key signed: a file that is not in this set needs one above them.
    public let revisions: HighestRevisions
}

// MARK: - Why a step is refused

/// Why the desk did not do what it was asked. In every case nothing was signed, or what was signed went nowhere.
public enum DeskRefusal: Error, Sendable, Equatable {
    /// Another step is not over.
    case busy
    /// The phone cannot read or write what it keeps now, or a newer version of the app wrote it. Nothing is lost.
    case storeNotReadable
    /// What the step made could not be kept, so it was given to nobody.
    case notKept
    /// The key is not the one the screen showed.
    case otherKeyHere
    /// The key does not sign now: `KeyStanding` says why.
    case notReady

    /// This build pins no recovery key.
    case noRecoveryKey
    /// The recovery key did not sign the root message, or it breaks a rule.
    case rootMessage(BankRefusal)
    /// The root message names another key, with this fingerprint.
    case namesAnotherKey(BankHash)
    /// The root message is not above the one that named this key, or, while the key waits, above all it was shown.
    case olderRootMessage
    /// A second root message names this key.
    case namedTwice

    /// The signing file is refused whole.
    case signingFile(SigningFileRefusal)
    /// The signing file brings a file that the last signed set has: no tool of ours writes it so.
    case signedAlready(BankHash)

    /// The Secure Enclave or the face check.
    case custody(KeyCustodyFailure)
}
