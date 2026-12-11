import Foundation

/// The pages a person scanned with the device's camera, as the camera handed them over (#167). The import reads them
/// through this port (R3): the app's camera adapter implements it, and the import screen hands it on unread. Contents,
/// layer and allowed imports: docs/architecture/modules.md.
public protocol ScannedPages: Sendable {
    /// How many pages were scanned. It is known at once, before any page is encoded, so that the import bounds it first
    /// (R8).
    var count: Int { get }
    /// The pages as one PDF, a page for each, in the order they were scanned. Encoding them takes time, so it runs off the
    /// main actor (R19). It throws when the pages cannot be encoded; a cancelled task stays a `CancellationError` (R3).
    func pdf() async throws -> Data
}
