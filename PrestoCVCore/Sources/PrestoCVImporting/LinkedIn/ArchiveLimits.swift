import BoundedZip

/// The bounds of LinkedIn's data archive, checked before the bytes they bound are read (R8; the analysis of #166): the
/// ZIP itself, its entries, the files the import reads one by one and together, and how much a file may inflate. They
/// are the bounds of the ZIP reader, which `LinkedIn/README.md` lists beside the bounds of a file's rows and cells.
public struct ArchiveLimits: Hashable, Sendable {
    public let maximumArchiveBytes: Int
    public let maximumEntries: Int
    public let maximumFileBytes: Int
    public let maximumTotalBytes: Int
    /// The bytes of a file once read, for each byte it takes in the archive.
    public let maximumCompressionRatio: Int

    public init(
        maximumArchiveBytes: Int, maximumEntries: Int, maximumFileBytes: Int, maximumTotalBytes: Int,
        maximumCompressionRatio: Int
    ) {
        self.maximumArchiveBytes = maximumArchiveBytes
        self.maximumEntries = maximumEntries
        self.maximumFileBytes = maximumFileBytes
        self.maximumTotalBytes = maximumTotalBytes
        self.maximumCompressionRatio = maximumCompressionRatio
    }

    /// An archive of 100 MB and 5,000 entries at most, 5 MB for each file the import reads and 10 MB for all of them, and
    /// 200 bytes read for each byte stored. The 100 MB are an assumption about the larger archives: the first email's
    /// is a few megabytes.
    public static let standard = ArchiveLimits(
        maximumArchiveBytes: 100_000_000, maximumEntries: 5_000, maximumFileBytes: 5_000_000,
        maximumTotalBytes: 10_000_000, maximumCompressionRatio: 200
    )

    var zip: ZipLimits {
        ZipLimits(
            maximumArchiveBytes: maximumArchiveBytes, maximumEntries: maximumEntries, maximumEntryBytes: maximumFileBytes,
            maximumTotalBytes: maximumTotalBytes, maximumCompressionRatio: maximumCompressionRatio
        )
    }
}
