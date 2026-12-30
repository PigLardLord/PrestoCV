// MARK: - The paths of the site

/// Where each file of the bank is, for one format and one generation of the recovery key (ADR 0048, section 1). The app
/// asks for these and a publication writes them.
public struct BankPaths: Sendable, Equatable {
    /// The format of the messages this version reads.
    public static let format = 1

    /// The folder that holds the others, with no slash at either end.
    public let folder: String

    public init(generation: Int) {
        folder = "bank/f\(Self.format)/r\(generation)"
    }

    public var manifest: String { folder + "/manifest.json" }
    public func rootMessage(epoch: Int) -> String { folder + "/root/\(epoch).json" }
    public func file(_ hash: BankHash) -> String { folder + "/files/\(hash.hex).json" }
}
