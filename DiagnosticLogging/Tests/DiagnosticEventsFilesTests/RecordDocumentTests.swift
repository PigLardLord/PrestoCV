import DiagnosticEvents
import Foundation
import Testing
@testable import DiagnosticEventsFiles

@Suite("The record's file as a document")
struct RecordDocumentTests {

    /// The longest word a record can hold
    private static func longWord(_ letter: Character) throws -> RecordWord {
        try #require(RecordWord(stored: String(repeating: letter, count: RecordWord.maximumLength)))
    }

    /// An event as large as the record lets one be: the most fields, each of the kind that takes most, every word as long as
    /// a word can be.
    private static func largestEvent(_ index: Int) throws -> RecordedEvent {
        let time = Date(timeIntervalSince1970: 1_796_601_600)
        let fields = try (0..<RecordedEvent.maximumFields).map { _ in
            RecordedField(key: try longWord("k"), value: .error(type: try longWord("t"), code: try longWord("c")))
        }
        let event = try #require(RecordWord(stored: "event\(index)" + String(repeating: "e", count: RecordWord.maximumLength - 10)))
        return RecordedEvent(
            level: .fault, category: try longWord("a"), event: event, fields: fields, first: time, last: time,
            count: RecordedEvent.maximumCount
        )
    }

    @Test("A record of the most events, each as large as an event can be, is written within the size it is read to, and reads back")
    func theLargestRecordReadsBack() throws {
        let events = try (0..<EventRetention.limit).map(Self.largestEvent)

        let data = try RecordDocument.data(of: events)

        #expect(data.count <= RecordDocument.maximumBytes, "\(data.count) bytes")
        #expect(try RecordDocument.events(in: data) == events)
    }
}
