/// What the Contact support screen reads (#621, ADR 0043): the support file as the person would send it, and the emptying
/// of the record it is made from. The screen owns this port (R3); its adapter is the composition's, over the record and
/// the device's facts, so that no record type reaches a view model (R5).
public protocol SupportFileReading: Sendable {
    /// The file's text as it would be sent, and what the record held when it was made.
    func file() async -> SupportFile
    /// Empties the record. Throws when it could not; a cancelled task stays a `CancellationError` (R3, R7).
    func clear() async throws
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
