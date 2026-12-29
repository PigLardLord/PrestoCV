import BankSigning
import Foundation
import Observation
import PhraseBankUpdates

// MARK: - The publication's screens

/// A publication, from the file the owner chose to the signature they send back: what it changes, a sample, a search,
/// the two comparisons, and the signature.
@MainActor @Observable
public final class PublicationViewModel {
    /// What the owner says they compared, each on its own, before the signature is offered.
    public enum Comparison: Sendable, CaseIterable {
        /// The fingerprint with the pull request's.
        case fingerprint
        /// The numbers with the report's.
        case numbers
    }

    /// The lines of each kind that a file's sample starts with, and that each request adds.
    public static let sampleSize = 10

    public private(set) var publication: Publication?
    public private(set) var refusal: ScreenRefusal?
    public private(set) var isWorking = false
    public private(set) var compared: Set<Comparison> = []
    /// What was signed on this screen. The publication is gone by then.
    public private(set) var signed: SignedSet?
    /// The signature's file for the share sheet.
    public private(set) var outgoing: URL?
    /// The words of the search, in the changed lines.
    public var search = ""

    private var sampleSizes: [Int: Int] = [:]
    private let desk: SigningDesk
    private let incomingFiles: any IncomingFiles
    private let outgoingFiles: any OutgoingFiles

    public init(desk: SigningDesk, incomingFiles: any IncomingFiles, outgoingFiles: any OutgoingFiles) {
        self.desk = desk
        self.incomingFiles = incomingFiles
        self.outgoingFiles = outgoingFiles
    }

    // MARK: Reading it

    /// Reads a signing file in place of what the screen shows. A refused one leaves the screen with no publication.
    public func open(_ file: URL) async {
        guard begin() else { return }
        defer { isWorking = false }
        close()
        do throws(ScreenRefusal) {
            let bytes = try await incomingFiles.read(file, limit: BankLimits.signingFile)
            publication = try await reviewed(bytes)
        } catch {
            refusal = error
        }
    }

    private func reviewed(_ bytes: Data) async throws(ScreenRefusal) -> Publication {
        do throws(DeskRefusal) {
            return try await desk.review(bytes)
        } catch {
            throw .desk(error)
        }
    }

    /// The fingerprint of what will be signed, or of what was.
    public var fingerprint: String? { (publication?.fingerprint ?? signed?.manifest.fingerprint)?.grouped }

    /// The sample of the file at `index` of the publication's changes, as far as the owner asked for.
    public func sample(ofFile index: Int) -> [ReviewedLine] {
        guard let file = file(index) else { return [] }
        return file.sample(size(ofFile: index))
    }

    public func hasMore(ofFile index: Int) -> Bool {
        guard let file = file(index) else { return false }
        return file.sample(size(ofFile: index)).count < file.lines.count
    }

    public func showMore(ofFile index: Int) {
        guard hasMore(ofFile: index) else { return }
        sampleSizes[index] = size(ofFile: index) + Self.sampleSize
    }

    /// The changed lines that hold every word of the search; none while it is empty.
    public var found: [FoundLine] { publication?.lines(with: search) ?? [] }

    private func size(ofFile index: Int) -> Int { sampleSizes[index] ?? Self.sampleSize }

    private func file(_ index: Int) -> FileChanges? {
        guard let changes = publication?.changes, changes.indices.contains(index) else { return nil }
        return changes[index]
    }

    // MARK: Signing it

    public func set(_ comparison: Comparison, done: Bool) {
        guard publication != nil, !isWorking else { return }
        if done { compared.insert(comparison) } else { compared.remove(comparison) }
    }

    public var canSign: Bool {
        publication != nil && !isWorking && compared == Set(Comparison.allCases)
    }

    /// Signs what the screen shows, with one face check, and makes the signature's file. After a face check that was
    /// closed the publication is still there; after a signature it is not, whatever comes of the file.
    /// - Parameter reason: what the face check says it is for.
    public func sign(reason: String) async {
        guard canSign, let publication, begin() else { return }
        defer { isWorking = false }
        do throws(DeskRefusal) {
            let set = try await desk.sign(publication, reason: reason)
            close()
            signed = set
        } catch {
            refusal = .desk(error)
            return
        }
        await makeSignatureFile()
    }

    /// Makes the signature's file again, after one that was not made or not sent.
    public func sendSignature() async {
        guard signed != nil, begin() else { return }
        defer { isWorking = false }
        await makeSignatureFile()
    }

    private func makeSignatureFile() async {
        guard let signed else { return }
        do throws(ScreenRefusal) {
            outgoing = try await outgoingFiles.make(signatureOf: signed)
        } catch {
            refusal = error
        }
    }

    /// The share sheet is closed.
    public func sent() { outgoing = nil }
    public func dismissRefusal() { refusal = nil }

    // MARK: State

    private func begin() -> Bool {
        guard !isWorking else { return false }
        isWorking = true
        refusal = nil
        return true
    }

    private func close() {
        publication = nil
        signed = nil
        outgoing = nil
        compared = []
        sampleSizes = [:]
        search = ""
    }
}
