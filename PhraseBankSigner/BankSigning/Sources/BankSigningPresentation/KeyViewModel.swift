import BankSigning
import Foundation
import Observation
import PhraseBankUpdates

/// Why a step of a screen did not end as asked, as a code that the screen words.
public enum ScreenRefusal: Error, Sendable, Equatable {
    case desk(DeskRefusal)
    /// The chosen file could not be read.
    case fileNotRead
    /// The file to send could not be made. What it holds is kept, and the step can be done again.
    case fileNotMade
}

// MARK: - The key's screen

/// The key: how it stands, its fingerprint, making one, sending its public half, and importing the root message that
/// names it or ends it.
@MainActor @Observable
public final class KeyViewModel {
    /// A file made for the share sheet.
    public enum Outgoing: Sendable, Equatable {
        case publicKey(URL)
        /// The signature of the last signed manifest, sent again.
        case signature(URL)
    }

    /// Nil until the first load ends.
    public private(set) var standing: KeyStanding?
    public private(set) var refusal: ScreenRefusal?
    public private(set) var isWorking = false
    public private(set) var outgoing: Outgoing?

    private let desk: SigningDesk
    private let incomingFiles: any IncomingFiles
    private let outgoingFiles: any OutgoingFiles

    public init(desk: SigningDesk, incomingFiles: any IncomingFiles, outgoingFiles: any OutgoingFiles) {
        self.desk = desk
        self.incomingFiles = incomingFiles
        self.outgoingFiles = outgoingFiles
    }

    /// The generation and the fingerprint of the recovery key this build pins, which the owner compares with the paper.
    /// Nil when it pins none.
    public var recovery: RecoveryPin? { desk.recovery }

    /// The 64 digits in groups of four; nil when there is no key.
    public var fingerprint: String? { standing?.key?.fingerprint.grouped }

    /// The last signed manifest, while the key may still sign.
    public var lastSigned: SignedSet? {
        if case .ready(_, _, let last) = standing { last } else { nil }
    }

    /// Whether the screen of a publication may open.
    public var canReview: Bool {
        if case .ready = standing { !isWorking } else { false }
    }

    // MARK: Steps

    public func load() async {
        await step { () async throws(ScreenRefusal) in
            standing = try await onDesk { desk async throws(DeskRefusal) in try await desk.standing() }
        }
    }

    /// Makes a key in place of the one on the screen. The screen asks first, since the old one ends.
    public func makeKey() async {
        guard let standing else { return }
        let shown = standing.key?.fingerprint
        await step { () async throws(ScreenRefusal) in
            self.standing = try await onDesk { desk async throws(DeskRefusal) in
                try await desk.makeKey(replacing: shown)
            }
        }
    }

    public func importRootMessage(from file: URL) async {
        await step { () async throws(ScreenRefusal) in
            let envelope = try await incomingFiles.read(file, limit: BankLimits.rootMessage)
            standing = try await onDesk { desk async throws(DeskRefusal) in
                try await desk.importRootMessage(envelope)
            }
        }
    }

    /// Makes the file that `phrase-bank root-key --public-key` takes: the 65 bytes of the public key.
    public func sendPublicKey() async {
        guard let key = standing?.key else { return }
        await step { () async throws(ScreenRefusal) in
            outgoing = .publicKey(try await outgoingFiles.make(key.publicKey, "signing-key-\(key.id).pub"))
        }
    }

    /// Makes the last signature's file again, for a sending that was lost.
    public func sendLastSignature() async {
        guard let lastSigned else { return }
        await step { () async throws(ScreenRefusal) in
            outgoing = .signature(try await outgoingFiles.make(signatureOf: lastSigned))
        }
    }

    /// The share sheet is closed.
    public func sent() { outgoing = nil }
    public func dismissRefusal() { refusal = nil }

    /// Runs one step at a time: a second tap while one runs does nothing.
    private func step(_ work: () async throws(ScreenRefusal) -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        refusal = nil
        do throws(ScreenRefusal) {
            try await work()
        } catch {
            refusal = error
        }
        isWorking = false
    }

    private func onDesk(
        _ work: (SigningDesk) async throws(DeskRefusal) -> KeyStanding
    ) async throws(ScreenRefusal) -> KeyStanding {
        do throws(DeskRefusal) {
            return try await work(desk)
        } catch {
            throw .desk(error)
        }
    }
}

// MARK: - Files, for both screens

extension IncomingFiles {
    func read(_ file: URL, limit: Int) async throws(ScreenRefusal) -> Data {
        do {
            return try await bytes(of: file, limit: limit)
        } catch {
            throw .fileNotRead
        }
    }
}

extension OutgoingFiles {
    func make(_ bytes: Data, _ name: String) async throws(ScreenRefusal) -> URL {
        do {
            return try await place(bytes, named: name)
        } catch {
            throw .fileNotMade
        }
    }

    /// The file that `phrase-bank envelope --signature` takes: the 64 raw bytes.
    func make(signatureOf set: SignedSet) async throws(ScreenRefusal) -> URL {
        try await make(set.signature, "\(set.manifest.epoch).\(set.manifest.version).sig")
    }
}
