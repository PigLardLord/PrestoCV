import DiagnosticLogging
import Foundation
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs

/// The adapter of `CoachRecordStore`: one file for each CV, `<folder>/Records/<CV id>.json`, of schema 1
/// (`CoachRecordFileV1`), with the protection and the backup of the session's file.
///
/// A file that does not read gives no record and stays as it is, so the page asks again; the log names the kind of
/// failure. A save writes over a damaged one, never over a link or one a newer app wrote.
extension CoachSessionFiles: CoachRecordStore {
    /// The largest record read or written: far more than the qualifications of any trade.
    static let maxRecordBytes = 65_536

    public func record(of cv: CVID) async -> CoachRecord? {
        guard case .real(let folder) = folders(through: .records) else { return nil }
        let reason: StaticString
        switch Self.read(cv, in: folder) {
        case .record(let record): return record
        case .absent: return nil
        case .newer: reason = "newer"
        case .damaged: reason = "damaged"
        case .unreadable: reason = "unreadable"
        }
        logger.error(.coach, "coach.record.unread", .token("reason", reason))
        return nil
    }

    public func save(_ record: CoachRecord) async throws(CoachRecordFailure) { try write(record) }

    public func change(
        recordOf cv: CVID, _ change: @Sendable (inout CoachRecord) -> Void
    ) async throws(CoachRecordFailure) {
        switch folders(through: .records) {
        case .absent: return
        case .foreign: break
        case .real(let folder):
            switch Self.read(cv, in: folder) {
            case .absent: return
            case .record(let kept):
                var record = kept
                change(&record)
                if record != kept { try write(record) }
                return
            case .newer, .damaged, .unreadable: break
            }
        }
        logger.error(.coach, "coach.record.notWritten", .token("of", "change"))
        throw CoachRecordFailure()
    }

    private func write(_ record: CoachRecord) throws(CoachRecordFailure) {
        do {
            let data = try CoachSessionFileV1.encoder().encode(CoachRecordFileV1(record))
            let folder = try madeFolders(through: .records)
            switch Self.read(record.cv, in: folder) {
            case .record, .absent, .damaged: break
            case .newer, .unreadable: throw CoachRecordFailure()
            }
            // Nothing is written that would not read back the same (R12)
            guard data.count <= Self.maxRecordBytes, CoachRecordFileV1.decode(data) == record else {
                throw CoachRecordFailure()
            }
            try data.write(to: Self.file(of: record.cv, in: folder), options: Self.writingOptions)
        } catch {
            logger.error(.coach, "coach.record.notWritten", .token("of", "save"))
            throw CoachRecordFailure()
        }
    }

    public func removeRecord(of cv: CVID) async throws(CoachRecordFailure) {
        switch folders(through: .records) {
        case .absent: return
        case .foreign: break
        case .real(let folder):
            do {
                try FileManager.default.removeItem(at: Self.file(of: cv, in: folder))
                return
            } catch {
                if Self.isGone(error) { return }
            }
        }
        logger.error(.coach, "coach.record.notWritten", .token("of", "remove"))
        throw CoachRecordFailure()
    }

    public func recorded() async -> [CVID] {
        guard case .real(let folder) = folders(through: .records) else { return [] }
        do {
            return try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted().compactMap { name in
                guard name.hasSuffix(Self.recordSuffix),
                      let id = UUID(uuidString: String(name.dropLast(Self.recordSuffix.count))),
                      Self.name(of: CVID(id)) == name else { return nil }
                return CVID(id)
            }
        } catch {
            logger.error(.coach, "coach.record.unread", .token("reason", "notListed"))
            return []
        }
    }

    // MARK: The file of a record

    private enum StoredRecord {
        case record(CoachRecord), absent, newer, damaged, unreadable
    }

    private static let recordSuffix = ".json"

    private static func name(of cv: CVID) -> String { cv.raw.uuidString + recordSuffix }

    private static func file(of cv: CVID, in folder: URL) -> URL {
        folder.appendingPathComponent(name(of: cv), isDirectory: false)
    }

    private static func read(_ cv: CVID, in folder: URL) -> StoredRecord {
        switch CoachFileBytes.read(file(of: cv, in: folder), maxBytes: maxRecordBytes, version: CoachRecordFileV1.version) {
        case .absent: return .absent
        case .newer: return .newer
        case .noEnvelope, .tooLarge: return .damaged
        case .unreadable: return .unreadable
        case .data(let data):
            guard let record = CoachRecordFileV1.decode(data), record.cv == cv else { return .damaged }
            return .record(record)
        }
    }
}

/// The file of a coach's record, schema 1 (R12): a DTO, apart from `CoachRecord`, decoded strictly like the session's.
/// `gender` and `years` are absent when the person did not say them.
struct CoachRecordFileV1: Codable, Equatable {
    static let version = 1

    let schemaVersion: Int
    let cv: String
    let market: String
    let trade: String
    let gender: String?
    let years: Int?
    let qualifications: [String: Bool]

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case schemaVersion, cv, market, trade, gender, years, qualifications
    }

    init(_ record: CoachRecord) {
        schemaVersion = Self.version
        cv = record.cv.raw.uuidString
        market = record.market.rawValue
        trade = record.trade
        gender = record.gender?.rawValue
        years = record.years
        qualifications = record.qualifications
    }

    init(from decoder: any Decoder) throws {
        try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        cv = try container.decode(String.self, forKey: .cv)
        market = try container.decode(String.self, forKey: .market)
        trade = try container.decode(String.self, forKey: .trade)
        gender = try container.decodeIfPresent(String.self, forKey: .gender)
        years = try container.decodeIfPresent(Int.self, forKey: .years)
        qualifications = try container.decode([String: Bool].self, forKey: .qualifications)
    }

    /// The record a file holds, or nil when any of it does not read.
    static func decode(_ data: Data) -> CoachRecord? {
        let file: CoachRecordFileV1
        do { file = try CoachSessionFileV1.decoder().decode(CoachRecordFileV1.self, from: data) } catch { return nil }
        let gender = file.gender.flatMap(Gender.init(rawValue:))
        guard file.schemaVersion == version, let id = UUID(uuidString: file.cv), id.uuidString == file.cv,
              let market = Market(rawValue: file.market), CoachSessionFileV1.isID(file.trade),
              (gender == nil) == (file.gender == nil), file.years.map({ $0 >= 0 }) ?? true,
              file.qualifications.keys.allSatisfy(CoachSessionFileV1.isID) else { return nil }
        return CoachRecord(
            cv: CVID(id), market: market, trade: file.trade, gender: gender, years: file.years,
            qualifications: file.qualifications)
    }
}
