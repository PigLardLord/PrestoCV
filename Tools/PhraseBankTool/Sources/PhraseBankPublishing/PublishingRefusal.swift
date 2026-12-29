import PhraseBankUpdates
import TradeCVs

// MARK: - Why a step is refused

public enum PublishingRefusal: Error, Sendable, Equatable {
    /// A file that has to be there is not.
    case missing(String)
    /// A file that has no place where it is.
    case unexpected(String)
    /// A signed message that the branch has not, of another generation than the one given.
    case otherGeneration(String, given: Int)
    /// A signed message, a payload or a list breaks a rule of ADR 0048, sections 2 and 3.
    case message(String, BankRefusal)
    /// A text of the bank that its reader refuses.
    case text(String, FormError)
    /// A built file that is not the one its entry names, or that the reader refuses.
    case file(String, BankFileRefusal)
    /// A built file that is not in the form the tool writes.
    case otherForm(String)
    /// The signing file cannot be made.
    case signingFile(SigningFileRefusal)
    /// The newest approved file of a market and part is not what its text builds.
    case notWhatTheTextBuilds(String)
    /// The approved list names a market and part that has no text.
    case noText(String)
    /// The text builds an older file of the list: the newer ones have to be dropped.
    case olderRevision(String)
    /// The approved list has an entry that was signed and that the last signed manifest left out for a newer one: a key
    /// never lists it again.
    case leftOutBefore(BankEntry)
    /// An entry whose revision is past the next one of its market and part.
    case skippedRevision(BankEntry, next: Int)
    /// A name that is not UTF-8, and that the branch has not.
    case misnamed(String)
    /// A signed message or a built file of the branch is not here, or has other bytes.
    case notAsMerged(String, branch: String)
    /// The branch has a root message of this epoch already.
    case mergedAlready(String, branch: String)
    /// The text still builds the file to be dropped: it has to change first.
    case droppedButBuilt(String)
    /// A hash that the approved list does not hold.
    case notApproved(BankHash)
    /// There are signed messages, and no recovery key was given to check them.
    case noRecoveryKey
    /// The chain starts with a `stop`, or there is no key to stop.
    case startsWithStop
    /// A `key` names the key of this earlier message.
    case keyNamedBefore(epoch: Int)
    /// After this message the chain would have no room for a full `stop`.
    case noRoomForStop
    /// No key signs: the chain is empty or ends with a `stop`.
    case noSigningKey
    /// The last key has no signed manifest yet, so there is nothing to serve with it.
    case noManifest(epoch: Int)
    /// The payload is not what its source rebuilds.
    case notTheRebuild
    /// The signature is not one strict DER sequence of two integers.
    case notStrictDER
    /// The signature is not of 64 raw bytes.
    case notRawSignature
    /// An address the monitor may not read.
    case notASite(String)
}

extension PublishingRefusal: CustomStringConvertible {
    public var description: String {
        switch self {
        case .missing(let path): "\(path): the file is not there"
        case .unexpected(let path): "\(path): the file has no place there"
        case .otherGeneration(let path, let given):
            "\(path): a new message of another generation than \(given), the one of --generation"
        case .message(let path, let refusal): "\(path): refused: \(refusal)"
        case .text(let path, let error): "\(path): \(error.path): \(error.reason)"
        case .file(let path, .unreadable(let error)): "\(path): \(error.path): \(error.reason)"
        case .file(let path, let refusal): "\(path): refused: \(refusal)"
        case .otherForm(let path): "\(path): the bytes are not those the tool writes for this file"
        case .signingFile(let refusal): "the signing file cannot be made: \(refusal)"
        case .notWhatTheTextBuilds(let path):
            "\(path): the newest approved file is not what this text builds; run `phrase-bank build`"
        case .noText(let path): "\(path): the approved list names this market and part, and its text is not there"
        case .olderRevision(let path): "\(path): the text builds an older approved file; drop the newer ones"
        case .leftOutBefore(let entry):
            "\(entry.market) \(entry.part) revision \(entry.revision) was signed and then left out, and cannot come "
                + "back: take the wrong lines out of the text, which makes a new file with a new revision"
        case .skippedRevision(let entry, let next):
            "\(DataRepository.approved): \(entry.market) \(entry.part) revision \(entry.revision) skips ahead: the "
                + "next one is \(next); give it that number"
        case .misnamed(let path): "\(path): the name is not UTF-8"
        case .notAsMerged(let path, let branch):
            "\(path): not as \(branch) has it: nothing signed or built is ever lost or changed; bring the clone up to "
                + "date, or put the file back"
        case .mergedAlready(let path, let branch):
            "\(path): \(branch) has this root message already; bring the clone up to date"
        case .droppedButBuilt(let path): "\(path): the text still builds the file to drop; change it first"
        case .notApproved(let hash): "\(hash.hex): the approved list does not hold this file"
        case .noRecoveryKey: "there are signed messages to check: give --recovery-key"
        case .startsWithStop: "the first root message has to be a key: there is none to stop"
        case .keyNamedBefore(let epoch): "root message \(epoch) named this key already; every change is to a new key"
        case .noRoomForStop: "the chain would have no room left for a full stop: a new recovery key is due"
        case .noSigningKey: "no key signs now: the next root message has to be a key"
        case .noManifest(let epoch): "epoch \(epoch) has no signed manifest yet"
        case .notTheRebuild: "the payload is not what its source rebuilds"
        case .notStrictDER: "the signature is not one strict DER sequence of two integers"
        case .notRawSignature: "the signature is not of 64 raw bytes"
        case .notASite(let address): "\(address): not https:// and a host alone, nor http:// on this machine"
        }
    }
}

/// Runs a rule of the messages and names the file it refused.
func naming<Value>(_ path: String, _ rule: () throws(BankRefusal) -> Value) throws(PublishingRefusal) -> Value {
    do throws(BankRefusal) {
        return try rule()
    } catch {
        throw .message(path, error)
    }
}
