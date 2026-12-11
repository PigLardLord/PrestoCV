import Foundation

/// What the Contact support screen reads (#621, ADR 0043): the support file as the person would send it, the emptying
/// of the record it is made from, and the copy of the file that a mail attaches or the share sheet sends. The screen owns
/// this port (R3); its adapter is the composition's, over the record, the device's facts and a folder of copies, so that
/// no record type reaches a view model (R5).
public protocol SupportFileReading: Sendable {
    /// The file's text as it would be sent, and what the record held when it was made.
    func file() async -> SupportFile
    /// Empties the record. Throws when it could not; a cancelled task stays a `CancellationError` (R3, R7).
    func clear() async throws
    /// Writes `text`, the file as the screen shows it, as a file of its own that a mail attaches or the share sheet sends;
    /// the adapter names it. Throws when it could not (R7).
    func copy(of text: String) async throws -> SharedFile
    /// Writes `data`, the PDF of the CV the person chose to attach (#680), as a file of its own under one neutral name,
    /// never the person's: the same way as `copy(of:)`. Throws when it could not (R7).
    func copy(ofCV data: Data) async throws -> SharedFile
    /// Removes a copy once the mail or the share that reads it has ended. A copy that cannot be removed is logged, not
    /// thrown: the next launch removes what is left. A copy already removed is left alone.
    func remove(_ copy: SharedFile) async
}

/// The support file: its text, as it would be sent, and what the record held.
public struct SupportFile: Hashable, Sendable {
    public enum Record: Hashable, Sendable {
        /// The record holds this many events, one or more
        case events(Int)
        case empty
        /// The record exists and could not be read: the file holds the facts only
        case unreadable
    }

    public let text: String
    public let record: Record

    public init(text: String, record: Record) {
        self.text = text
        self.record = record
    }
}
