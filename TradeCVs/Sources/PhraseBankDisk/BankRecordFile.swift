import Foundation
import PhraseBankUpdates

// MARK: - The refresh's record

/// The adapter of `BankRecordStore`: `refresh.json`, of schema 1 (`BankRecordFileV1`). A damaged file throws when it is
/// read and is written over by the next save: losing it costs a check of the site. One that cannot be read now, or that
/// a newer version of the app wrote, is left as it is by a save (R12), and removed by `remove()` like any other.
///
/// The composition makes one for the app, and the actor serves its calls one at a time.
public actor BankRecordFile: BankRecordStore {
    private var folder: BankFolder
    private var file: URL { folder.url.appendingPathComponent("refresh.json") }

    /// - Parameter folder: the bank's own folder, which the bank's stores share. It is made at the first write.
    public init(folder: URL, protection: any BankFolderProtecting) {
        self.folder = BankFolder(folder, protection: protection)
    }

    public func load() async throws -> BankRefreshRecord? {
        guard try folder.exists() else { return nil }
        return try BankRecordFileV1.read(file)?.record
    }

    public func save(_ record: BankRefreshRecord) async throws {
        try folder.prepare()
        do throws(BankDiskFailure) {
            _ = try BankRecordFileV1.read(file)
        } catch {
            guard error == .damaged else { throw error }
        }
        try BankRecordFileV1(record).write(to: file)
    }

    public func remove() async throws {
        guard try folder.exists() else { return }
        // A write that did not end left the times too.
        try WholeFile.remove(WholeFile.partial(of: file))
        try WholeFile.remove(file)
        try WholeFile.synchronize(folder: folder.url)
    }
}

/// The file of the record, schema 1. Times are whole seconds since 1970, rounded down: a time later than the one given
/// could read as later than the clock's.
struct BankRecordFileV1: StoredFormat {
    static let version = 1
    /// Far more than the record of a list's thousand files.
    static let maxBytes = 256 * 1_024
    private static let times = 0...253_402_300_799
    private static let builds = 1...9_007_199_254_740_991

    struct SetAside: Codable, Equatable {
        let sha256: String
        let build: Int

        init(sha256: String, build: Int) {
            self.sha256 = sha256
            self.build = build
        }

        private enum CodingKeys: String, CodingKey, CaseIterable { case sha256, build }

        init(from decoder: any Decoder) throws {
            let fields = try StrictFields<CodingKeys>(decoder)
            sha256 = try fields.value(.sha256, String.self)
            build = try fields.number(.build, in: BankRecordFileV1.builds)
        }
    }

    let schemaVersion: Int
    let lastCheck: Int?
    let lastSuccess: Int?
    let setAside: [SetAside]
    let record: BankRefreshRecord

    init(_ record: BankRefreshRecord) {
        func seconds(_ date: Date?) -> Int? { date.flatMap { Int(exactly: $0.timeIntervalSince1970.rounded(.down)) } }
        schemaVersion = Self.version
        lastCheck = seconds(record.lastCheck)
        lastSuccess = seconds(record.lastSuccess)
        setAside = record.setAside.map { SetAside(sha256: $0.key.hex, build: $0.value) }
            .sorted { $0.sha256 < $1.sha256 }
        self.record = Self.record(lastCheck, lastSuccess, record.setAside)
    }

    private static func record(
        _ lastCheck: Int?, _ lastSuccess: Int?, _ setAside: [BankHash: Int]
    ) -> BankRefreshRecord {
        func date(_ seconds: Int?) -> Date? { seconds.map { Date(timeIntervalSince1970: TimeInterval($0)) } }
        return BankRefreshRecord(lastCheck: date(lastCheck), lastSuccess: date(lastSuccess), setAside: setAside)
    }

    private enum CodingKeys: String, CodingKey, CaseIterable { case schemaVersion, lastCheck, lastSuccess, setAside }

    init(from decoder: any Decoder) throws {
        let fields = try StrictFields<CodingKeys>(decoder)
        schemaVersion = try fields.value(.schemaVersion, Int.self)
        lastCheck = try fields.optional(.lastCheck, Int.self)
        lastSuccess = try fields.optional(.lastSuccess, Int.self)
        guard [lastCheck, lastSuccess].allSatisfy({ $0.map(Self.times.contains) ?? true }) else {
            throw fields.invalid("a time out of its range")
        }
        setAside = try fields.value(.setAside, [SetAside].self)
        var builds: [BankHash: Int] = [:]
        for file in setAside {
            guard let hash = BankHash(file.sha256), builds.updateValue(file.build, forKey: hash) == nil else {
                throw fields.invalid("a hash that is none, or is there twice")
            }
        }
        record = Self.record(lastCheck, lastSuccess, builds)
    }
}
