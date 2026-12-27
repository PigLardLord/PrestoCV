/// What the app keeps to decide when to ask for a rating (#842): it stays on the device.
public struct RatingRecord: Hashable, Sendable {
    /// The PDFs saved or sent so far.
    public var sharedPDFs: Int
    /// The version of the app that last asked, nil while none has.
    public var askedVersion: String?

    public init(sharedPDFs: Int = 0, askedVersion: String? = nil) {
        self.sharedPDFs = sharedPDFs
        self.askedVersion = askedVersion
    }
}

/// Keeps the rating record; its adapter, `RatingRecordFile` in `PrestoCVComposition`, keeps it outside the CV store.
public protocol RatingRecordKeeping: Sendable {
    /// The record as last kept; an empty one while none was kept or it cannot be read.
    func record() async -> RatingRecord
    /// Keeps `record`. A record that cannot be written is let go: the app then counts again from the last one kept.
    func keep(_ record: RatingRecord) async
}
