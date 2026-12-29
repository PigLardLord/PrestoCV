import Foundation
import PhraseBankUpdates

// MARK: - The root messages of a generation

/// The whole chain of a generation, from its first message, each verified with the recovery key by the device's own
/// reader. A device has only the messages above its release's epoch; the tool has them all, so it also refuses a key
/// named twice (ADR 0048, section 3).
struct RootChain {
    private(set) var messages: [RootMessage] = []

    /// Reads the messages from epoch 1 until one is missing.
    init(
        recoveryKey: BankKey, cryptography: any BankCryptography, path: (Int) -> String, read: (Int) throws -> Data?
    ) throws {
        while let envelope = try read(epoch + 1) {
            let path = path(epoch + 1)
            let message = try naming(path) { () throws(BankRefusal) in
                guard bytes + envelope.count <= BankLimits.chain else { throw .chainTooLong }
                return try RootMessage(
                    verifying: envelope, by: recoveryKey, epoch: epoch + 1, cryptography: cryptography)
            }
            try check(message.action)
            messages.append(message)
        }
    }

    /// A chain with no message yet.
    init() {}

    /// The epoch of the last message; 0 when there is none.
    var epoch: Int { messages.count }
    var bytes: Int { messages.reduce(0) { $0 + $1.envelope.count } }

    /// The key that signs the manifests now; nil before the first `key` and after a `stop`.
    var signingKey: BankKey? {
        if case .key(let key) = messages.last?.action { key } else { nil }
    }

    /// The key of an epoch, nil for that of a `stop` or for one that is not there.
    func key(of epoch: Int) -> BankKey? {
        guard messages.indices.contains(epoch - 1), case .key(let key) = messages[epoch - 1].action else { return nil }
        return key
    }

    /// Whether an action may come next: the first message is a `key`, and a `key` names a new one.
    func check(_ action: RootMessageContent.Action) throws(PublishingRefusal) {
        switch action {
        case .stop:
            guard !messages.isEmpty else { throw .startsWithStop }
        case .key(let key):
            if let earlier = messages.first(where: { $0.action == .key(key) }) {
                throw .keyNamedBefore(epoch: earlier.epoch)
            }
        }
    }

    /// Whether a message may be added: `check(_:)`, its epoch, and the room it leaves. A `key` leaves room for a `stop`
    /// of the largest size, so that a chain can always be stopped.
    func check(
        _ content: RootMessageContent, as message: UnsignedBankMessage, at path: String
    ) throws(PublishingRefusal) {
        guard content.epoch == epoch + 1 else { throw .message(path, .epoch) }
        try check(content.action)
        let size = bytes + message.envelopeSize
        switch content.action {
        case .key:
            guard size + BankLimits.rootMessage <= BankLimits.chain else { throw .noRoomForStop }
        case .stop:
            guard size <= BankLimits.chain else { throw .message(path, .chainTooLong) }
        }
    }
}
