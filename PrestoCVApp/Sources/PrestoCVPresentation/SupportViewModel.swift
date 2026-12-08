import Foundation
import Observation
import PrestoCVWorkflowPorts

/// The Contact support screen (#621, ADR 0043): the support file the person can read before they write, the way to write
/// without it, and the emptying of the record the file is made from, as codes the view words (R13). Each time the screen
/// opens it reads the file again, so it shows what would be sent now.
@MainActor
@Observable
public final class SupportViewModel {

    public private(set) var state: SupportState = .loading
    /// The file's text, as it would be sent
    public private(set) var file = ""
    /// The language the file is written in, as a language tag: always English, for support, whatever the screen's language
    public let fileLanguage = "en"
    /// What the record held when the file was made
    public private(set) var record: SupportRecord = .empty
    /// The last Clear could not empty the record; the record and the file are as they were
    public private(set) var clearFailed = false
    /// Counts the Clears that emptied the record, so that the view tells each one once, when the file shows what it left
    public private(set) var cleared = 0
    /// Counts the Clears that could not, so that the view tells each one once, also when one fails after another
    public private(set) var clearFailures = 0
    /// The mail with nothing attached, to the support address with no subject and no body; nil when the address makes no
    /// mail link, and the screen then offers no way to write
    public let mailWithoutFile: URL?

    @ObservationIgnored private let reading: any SupportFileReading
    /// Counts the reads begun, so that only the latest one shows
    @ObservationIgnored private var reads = 0
    @ObservationIgnored private var isClearing = false

    public init(reading: any SupportFileReading, supportAddress: String) {
        self.reading = reading
        mailWithoutFile = SupportMail.link(to: supportAddress)
    }

    /// Whether Clear is offered: once the file shows, while the record holds something to empty, an unreadable record
    /// included.
    public var offersClear: Bool {
        state == .shown && record != .empty
    }

    /// Reads the file as it would be sent now. A read that a later one overtook shows nothing.
    public func load() async {
        reads += 1
        let read = reads
        let made = await reading.file()
        guard read == reads else { return }
        show(made)
    }

    /// Empties the record, then shows the file as it now is. A Clear while one runs does nothing. When the record could not
    /// be emptied, the file stays as it was and the view says so.
    public func clear() async {
        guard !isClearing else { return }
        isClearing = true
        defer { isClearing = false }
        clearFailed = false
        do {
            try await reading.clear()
        } catch is CancellationError {
            return
        } catch {
            clearFailed = true
            clearFailures += 1
            return
        }
        reads += 1
        let read = reads
        let made = await reading.file()
        if read == reads { show(made) }
        cleared += 1
    }

    private func show(_ made: SupportFile) {
        file = made.text
        record = switch made.record {
        case .events: .holdsEvents
        case .empty: .empty
        case .unreadable: .unreadable
        }
        state = .shown
    }
}

public enum SupportState: Hashable, Sendable { case loading, shown }

/// What the record held when the file was made: events, nothing, or a record that could not be read, of which the file
/// holds the facts only.
public enum SupportRecord: Hashable, Sendable { case holdsEvents, empty, unreadable }

/// The mail link to support, with no subject and no body, so that nothing about the person or the device goes with it
/// unless they attach the file themselves.
enum SupportMail {
    static func link(to address: String) -> URL? {
        var link = URLComponents()
        link.scheme = "mailto"
        link.path = address
        return link.url
    }
}
