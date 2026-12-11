import DiagnosticEvents
import DiagnosticLogging
import Foundation
import Synchronization
import Testing

@Suite("The text of the support file")
struct SupportReportTests {
    private let phone = DeviceFacts(appVersion: "1.1", build: "205", systemVersion: "26.5", family: .iPhone, model: "iPhone17,1")

    @Test("The facts, then the events newest first, one per line, in UTC to the minute, a repeat with its count")
    func linesOfAFullRecord() throws {
        let kept = recorded([
            (entry(.notice, "draft.availability", .flag("available", false), .token("reason", "deviceNotEligible")), minute(-2_879)),
            (entry(.error, "import.failed", .token("kind", "text"), .error(SampleFailure.broken), .token("limit", "characters"),
                   .duration("elapsed", .milliseconds(12) + .microseconds(340))), minute(-30)),
            (entry(.notice, "draft.availability", .flag("available", false), .token("reason", "deviceNotEligible")), minute(642)),
        ])

        let lines = SupportReport.text(facts: phone, events: kept).split(separator: "\n", omittingEmptySubsequences: false)

        #expect(lines == [
            "App: 1.1 (205)",
            "System: iOS 26.5",
            "Device: iPhone",
            "Events, newest first (UTC):",
            "2026-12-07 10:42 notice draft.availability available=false reason=deviceNotEligible (2 times since 2026-12-05 00:01)",
            "2026-12-06 23:30 error import.failed kind=text error=SampleFailure.broken limit=characters elapsed=12.3ms",
            "",
        ])
    }

    @Test("An empty record says so after the facts")
    func emptyRecord() {
        #expect(SupportReport.text(facts: phone, events: []) == """
            App: 1.1 (205)
            System: iOS 26.5
            Device: iPhone
            Events: none

            """)
    }

    @Test("A record that could not be read says so, and lists nothing")
    func unreadableRecord() {
        #expect(SupportReport.text(facts: phone, events: nil).hasSuffix("Device: iPhone\nEvents: the record could not be read\n"))
    }

    @Test("Each family names its system and itself, never the model", arguments: [
        (DeviceFamily.iPhone, "iOS", "iPhone"), (.iPad, "iPadOS", "iPad"), (.mac, "macOS", "Mac"), (.vision, "visionOS", "Vision Pro"),
        (.other, "iOS", "other"),
    ])
    func families(family: DeviceFamily, system: String, name: String) {
        let facts = DeviceFacts(appVersion: "1.1", build: "205", systemVersion: "26.5", family: family, model: "Model7,3")

        let text = SupportReport.text(facts: facts, events: [])

        #expect(text.contains("System: \(system) 26.5\nDevice: \(name)\n"))
        #expect(!text.contains("Model7"))
    }

    @Test("A duration is written in milliseconds with one decimal, rounded half away from zero", arguments: [
        (Duration.zero, "0.0ms"), (.microseconds(49), "0.0ms"), (.microseconds(50), "0.1ms"), (.milliseconds(41) + .microseconds(660), "41.7ms"),
        (.seconds(12), "12000.0ms"), (.zero - .seconds(1) - .microseconds(250), "-1000.3ms"),
    ])
    func durations(duration: Duration, text: String) {
        let kept = recorded([(entry(.error, "sample.slow", .duration("elapsed", duration)), minute(0))])

        #expect(SupportReport.text(facts: phone, events: kept).contains("sample.slow elapsed=\(text)\n"))
    }

    @Test("Times are the UTC calendar's, across days, months, leap days and years", arguments: [
        (0.0, "1970-01-01 00:00"), (59.0, "1970-01-01 00:00"), (951_782_400.0, "2000-02-29 00:00"),
        (1_835_481_599.0, "2028-02-29 23:59"), (1_830_297_599.0, "2027-12-31 23:59"), (-60.0, "1969-12-31 23:59"),
        (1e15, "?"),
    ])
    func times(seconds: Double, text: String) throws {
        let at = Date(timeIntervalSince1970: seconds)
        let event = RecordedEvent(
            level: .error, category: try word("sample"), event: try word("sample.failed"), fields: [], first: at, last: at, count: 1
        )

        #expect(SupportReport.text(facts: phone, events: [event]).contains("\n\(text) error sample.failed\n"))
    }
}

@Suite("The device's facts")
struct DeviceFactsTests {

    @Test("A model identifier names its family", arguments: [
        ("iPhone17,1", DeviceFamily.iPhone), ("iPhone18,2", .iPhone), ("iPad16,3", .iPad), ("Mac16,10", .mac),
        ("MacBookPro18,1", .mac), ("iMac21,1", .mac), ("Macmini9,1", .mac), ("RealityDevice14,1", .vision),
        ("arm64", .other), ("x86_64", .other), ("iPhone", .other), ("iPhoneX", .other), ("", .other),
    ])
    func families(model: String, family: DeviceFamily) {
        #expect(DeviceFamily(model: model) == family)
    }

    @Test("The system is the family's, with its version")
    func system() {
        #expect(DeviceFacts(appVersion: "1", build: "1", systemVersion: "26.5", family: .iPad, model: "iPad16,3").system == "iPadOS 26.5")
        #expect(DeviceFacts(appVersion: "1", build: "1", systemVersion: "26.1", family: .mac, model: "Mac16,10").system == "macOS 26.1")
    }
}

@Suite("The logger that keeps entries in the record")
struct StoringLoggerTests {

    @Test("Each entry goes to the store as it is, with the time the logger reads")
    func entriesGoToTheStore() {
        let store = ListStore()
        let logger = StoringLogger(store: store, now: { minute(7) })

        logger.error(.sample, "sample.failed", .count("pages", 2))
        logger.notice(.sample, "sample.chosen")

        #expect(store.entries.map(\.0) == [
            LogEntry(level: .error, category: .sample, event: "sample.failed", fields: [.count("pages", 2)]),
            LogEntry(level: .notice, category: .sample, event: "sample.chosen", fields: []),
        ])
        #expect(store.entries.map(\.1) == [minute(7), minute(7)])
    }
}

/// A store that lists what it was given.
private final class ListStore: EventStoring {
    private let given = Mutex<[(LogEntry, Date)]>([])

    var entries: [(LogEntry, Date)] { given.withLock { $0 } }

    func record(_ entry: LogEntry, at time: Date) {
        given.withLock { $0.append((entry, time)) }
    }

    func events(at time: Date) async throws(EventRecordFailure) -> [RecordedEvent] { [] }

    func clear() async throws(EventRecordFailure) {}
}
