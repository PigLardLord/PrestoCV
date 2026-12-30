import DiagnosticLogging
import Foundation
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs

/// The adapter of `CoachRecordStore`: one file for each CV, `<folder>/Records/<CV id>.json`, of schema 2
/// (`CoachRecordFileV2`), with the protection and the backup of the session's file.
///
/// A file that does not read gives no record and stays as it is, so the page asks again; the log names the kind of
/// failure. A record of schema 1 reads, and the next save writes it as schema 2. A save writes over a damaged one,
/// never over a link or one a newer app wrote.
extension CoachSessionFiles: CoachRecordStore {
    /// The largest record read or written: more than the longest texts of the person and the lines of any trade.
    static let maxRecordBytes = 262_144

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
            let data = try CoachSessionFileV1.encoder().encode(CoachRecordFileV2(record))
            let folder = try madeFolders(through: .records)
            switch Self.read(record.cv, in: folder) {
            case .record, .absent, .damaged: break
            case .newer, .unreadable: throw CoachRecordFailure()
            }
            // Nothing is written that would not read back the same (R12)
            guard data.count <= Self.maxRecordBytes, CoachRecordFileV2.decode(data) == record else {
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
        let file = file(of: cv, in: folder)
        switch CoachFileBytes.read(file, maxBytes: maxRecordBytes, version: CoachRecordFileV2.version) {
        case .absent: return .absent
        case .newer: return .newer
        case .noEnvelope, .tooLarge: return .damaged
        case .unreadable: return .unreadable
        case .data(let data):
            guard let record = CoachRecordFileV2.decode(data), record.cv == cv else { return .damaged }
            return .record(record)
        }
    }
}

/// The file of a coach's record, schema 2 (R12): a DTO, apart from `CoachRecord`, decoded strictly like the session's.
/// A key is absent when there is nothing to say: `market` and `trade` for a trade in the person's own words, `gender`
/// and `years` when they were not said, `profile` in a record that was schema 1.
struct CoachRecordFileV2: Codable, Equatable {
    static let version = 2

    let schemaVersion: Int
    let cv: String
    let market: String?
    let trade: String?
    let gender: String?
    let years: Int?
    let qualifications: [String: Bool]
    let profile: Profile?

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case schemaVersion, cv, market, trade, gender, years, qualifications, profile
    }

    init(_ record: CoachRecord) {
        schemaVersion = Self.version
        cv = record.cv.raw.uuidString
        market = record.market?.rawValue
        trade = record.trade
        gender = record.gender?.rawValue
        years = record.years
        qualifications = record.qualifications
        profile = record.profile.map(Profile.init)
    }

    init(from decoder: any Decoder) throws {
        try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        cv = try container.decode(String.self, forKey: .cv)
        market = try container.decodeIfPresent(String.self, forKey: .market)
        trade = try container.decodeIfPresent(String.self, forKey: .trade)
        gender = try container.decodeIfPresent(String.self, forKey: .gender)
        years = try container.decodeIfPresent(Int.self, forKey: .years)
        qualifications = try container.decode([String: Bool].self, forKey: .qualifications)
        profile = try container.decodeIfPresent(Profile.self, forKey: .profile)
    }

    /// The record a file of either schema holds, or nil when any of it does not read. One of schema 1 is one of schema
    /// 2 with a market and a trade, and no profile.
    static func decode(_ data: Data) -> CoachRecord? {
        let file: CoachRecordFileV2
        do { file = try CoachSessionFileV1.decoder().decode(CoachRecordFileV2.self, from: data) } catch { return nil }
        switch file.schemaVersion {
        case 1: return file.trade == nil || file.profile != nil ? nil : file.record
        case version: return file.record
        default: return nil
        }
    }

    private var record: CoachRecord? {
        let gender = gender.flatMap(Gender.init(rawValue:)), market = market.flatMap(Market.init(rawValue:))
        guard let id = UUID(uuidString: cv), id.uuidString == cv,
              (market == nil) == (self.market == nil), (gender == nil) == (self.gender == nil),
              trade.map({ market != nil && CoachSessionFileV1.isID($0) }) ?? true,
              years.map({ $0 >= 0 }) ?? true, qualifications.keys.allSatisfy(CoachSessionFileV1.isID),
              profile.map(\.isValid) ?? true else { return nil }
        return CoachRecord(cv: CVID(id), market: market, trade: trade, gender: gender, years: years,
                           qualifications: qualifications, profile: profile?.record)
    }

    // MARK: The profile

    /// What a `ProfileRecord` holds.
    struct Profile: Codable, Equatable {
        let qualities: [Quality]
        let aboutThem: String?
        let declined: [String]?
        let used: Used?

        private enum CodingKeys: String, CodingKey, CaseIterable { case qualities, aboutThem, declined, used }

        init(_ profile: ProfileRecord) {
            qualities = profile.qualities.map(Quality.init)
            aboutThem = profile.aboutThem
            declined = profile.choice.declined
            used = profile.choice.used.map(Used.init)
        }

        init(from decoder: any Decoder) throws {
            try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
            let container = try decoder.container(keyedBy: CodingKeys.self)
            qualities = try container.decode([Quality].self, forKey: .qualities)
            aboutThem = try container.decodeIfPresent(String.self, forKey: .aboutThem)
            declined = try container.decodeIfPresent([String].self, forKey: .declined)
            used = try container.decodeIfPresent(Used.self, forKey: .used)
        }

        /// A used profile is a text, and took the place of another one that a CV can hold.
        var isValid: Bool {
            qualities.allSatisfy { !$0.label.isEmpty } && used.map { used in
                !used.text.isEmpty && used.text != used.before && [used.text, used.before].allSatisfy {
                    $0.utf8.count <= CVLimits.maxTextBytes && $0.count <= CVLimits.maxTextCharacters
                }
            } ?? true
        }

        var record: ProfileRecord {
            ProfileRecord(qualities: qualities.map { .init(label: $0.label, token: $0.token) }, aboutThem: aboutThem,
                          choice: ProfileChoice(declined: declined, used: used?.profile))
        }
    }

    /// The profile the person used, with the text it took the place of.
    struct Used: Codable, Equatable {
        let before: String
        let text: String
        let edited: Bool

        private enum CodingKeys: String, CodingKey, CaseIterable { case before, text, edited }

        init(_ used: UsedProfile) {
            before = used.before
            text = used.text
            edited = used.isEdited
        }

        init(from decoder: any Decoder) throws {
            try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
            let container = try decoder.container(keyedBy: CodingKeys.self)
            before = try container.decode(String.self, forKey: .before)
            text = try container.decode(String.self, forKey: .text)
            edited = try container.decode(Bool.self, forKey: .edited)
        }

        var profile: UsedProfile { UsedProfile(before: before, text: text, isEdited: edited) }
    }

    /// A quality: its words, and the option it was, absent for the person's own.
    struct Quality: Codable, Equatable {
        let label: String
        let token: String?

        private enum CodingKeys: String, CodingKey, CaseIterable { case label, token }

        init(_ quality: ProfileAnswers.Quality) {
            label = quality.label
            token = quality.token
        }

        init(from decoder: any Decoder) throws {
            try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
            let container = try decoder.container(keyedBy: CodingKeys.self)
            label = try container.decode(String.self, forKey: .label)
            token = try container.decodeIfPresent(String.self, forKey: .token)
        }
    }
}
