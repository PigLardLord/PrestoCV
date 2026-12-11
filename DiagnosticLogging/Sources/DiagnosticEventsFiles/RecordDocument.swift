import DiagnosticEvents
import DiagnosticLogging
import Foundation

/// The record's file, schema 1 (ADR 0043): its events as JSON, keys sorted, times in whole minutes since 1970. It is read
/// back strictly, as any persisted file is (R8): a newer schema, a file past its size, more events than the record keeps, an
/// unknown level or kind, a word a log entry cannot give, or a count or time out of bounds make it unreadable, so that only
/// what a log entry can carry ever reaches the support file.
enum RecordDocument {
    enum Failure: Error {
        case tooLarge
    }

    static let schemaVersion = 1
    /// The largest file read: the record's 100 events take some 40 KB, and the largest they can be, with 32 fields of the
    /// longest words, some 1.5 MB
    static let maximumBytes = 2 * 1_024 * 1_024
    /// The most fields an event may have
    static let maximumFields = RecordedEvent.maximumFields
    /// The latest minute a time may be, in the year 2200
    static let latestMinute = 120_000_000

    // MARK: Writing

    static func data(of events: [RecordedEvent]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(Document(schemaVersion: schemaVersion, events: events.map(StoredEvent.init)))
    }

    // MARK: Reading

    /// The bytes of the file, if it is not larger than the record can be.
    static func read(_ file: URL) throws -> Data {
        let size = try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int ?? 0
        guard size <= maximumBytes else { throw Failure.tooLarge }
        let data = try Data(contentsOf: file)
        guard data.count <= maximumBytes else { throw Failure.tooLarge }
        return data
    }

    static func events(in data: Data) throws(EventRecordFailure) -> [RecordedEvent] {
        let document: Document
        do {
            document = try JSONDecoder().decode(Document.self, from: data)
        } catch {
            throw .unreadable
        }
        guard document.schemaVersion == schemaVersion, document.events.count <= EventRetention.limit else { throw .unreadable }
        return try document.events.map { stored throws(EventRecordFailure) in try stored.recorded() }
    }

    // MARK: The JSON

    private struct Document: Codable {
        let schemaVersion: Int
        let events: [StoredEvent]
    }

    private struct StoredEvent: Codable {
        let level: String
        let category: String
        let event: String
        let fields: [StoredField]
        let first: Int
        let last: Int
        let count: Int

        init(_ event: RecordedEvent) {
            level = Self.name(of: event.level)
            category = event.category.text
            self.event = event.event.text
            fields = event.fields.map(StoredField.init)
            first = Self.minutes(event.first)
            last = Self.minutes(event.last)
            count = event.count
        }

        func recorded() throws(EventRecordFailure) -> RecordedEvent {
            guard
                let level = LogLevel.allCases.first(where: { Self.name(of: $0) == level }),
                let category = RecordWord(stored: category), let event = RecordWord(stored: event),
                fields.count <= RecordDocument.maximumFields,
                (0...RecordDocument.latestMinute).contains(first), (first...RecordDocument.latestMinute).contains(last),
                (1...RecordedEvent.maximumCount).contains(count)
            else { throw .unreadable }
            return RecordedEvent(
                level: level, category: category, event: event,
                fields: try fields.map { stored throws(EventRecordFailure) in try stored.field() },
                first: Date(timeIntervalSince1970: Double(first) * 60), last: Date(timeIntervalSince1970: Double(last) * 60),
                count: count
            )
        }

        private static func name(of level: LogLevel) -> String {
            switch level {
            case .debug: "debug"
            case .info: "info"
            case .notice: "notice"
            case .error: "error"
            case .fault: "fault"
            }
        }

        private static func minutes(_ time: Date) -> Int {
            let minutes = (time.timeIntervalSince1970 / 60).rounded(.down)
            return minutes.isFinite ? Int(min(max(minutes, 0), Double(RecordDocument.latestMinute))) : 0
        }
    }

    /// A field: its key, its kind, and the one value its kind has.
    private struct StoredField: Codable {
        let key: String
        let kind: String
        var number: Int64?
        var flag: Bool?
        var word: String?
        var code: String?

        init(_ field: RecordedField) {
            key = field.key.text
            switch field.value {
            case .count(let count):
                kind = "count"
                number = Int64(count)
            case .duration(let microseconds):
                kind = "duration"
                number = microseconds
            case .flag(let value):
                kind = "flag"
                flag = value
            case .token(let token):
                kind = "token"
                word = token.text
            case .error(let type, let errorCode):
                kind = "error"
                word = type.text
                code = errorCode?.text
            }
        }

        func field() throws(EventRecordFailure) -> RecordedField {
            guard let key = RecordWord(stored: key) else { throw .unreadable }
            let value: RecordedField.Value
            switch (kind, number, flag, word, code) {
            case ("count", let number?, nil, nil, nil):
                guard let count = Int(exactly: number) else { throw .unreadable }
                value = .count(count)
            case ("duration", let number?, nil, nil, nil):
                value = .duration(microseconds: number)
            case ("flag", nil, let flag?, nil, nil):
                value = .flag(flag)
            case ("token", nil, nil, let word?, nil):
                guard let token = RecordWord(stored: word) else { throw .unreadable }
                value = .token(token)
            case ("error", nil, nil, let word?, let code):
                guard let type = RecordWord(stored: word) else { throw .unreadable }
                let errorCode = try code.map { text throws(EventRecordFailure) in
                    guard let word = RecordWord(stored: text) else { throw .unreadable }
                    return word
                }
                value = .error(type: type, code: errorCode)
            default:
                throw .unreadable
            }
            return RecordedField(key: key, value: value)
        }
    }
}
