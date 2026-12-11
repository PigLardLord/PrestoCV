import DiagnosticEvents
import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Testing

@Suite("What the last run left behind")
struct PreviousRunTests {
    @Test(
        "The last token says how the run before ended",
        arguments: [
            (RunPhase?.none, PreviousRun.none),
            (.ended, .none),
            (.background, .systemClosed),
            (.foreground, .unexpected(.foreground)),
            (.launching, .unexpected(.launching)),
        ]
    )
    func reading(_ last: RunPhase?, _ expected: PreviousRun) {
        #expect(PreviousRun(last: last) == expected)
    }

    @Test("An unexpected end is a notice with the phase, a system close is info, a normal end says nothing")
    func reporting() {
        let log = RecordingLogger()
        PreviousRun(last: .foreground).report(to: log)
        PreviousRun(last: .launching).report(to: log)
        PreviousRun(last: .background).report(to: log)
        PreviousRun(last: .ended).report(to: log)
        PreviousRun(last: nil).report(to: log)

        #expect(log.events == ["launch.previousEnded", "launch.previousEnded", "launch.previousEnded"])
        #expect(log.entries.map(\.level) == [.notice, .notice, .info])
        #expect(log.entries.map(\.line) == [
            "launch.previousEnded phase=foreground", "launch.previousEnded phase=launching",
            "launch.previousEnded phase=background",
        ])
        #expect(log.entries.allSatisfy { $0.category == .launch })
    }
}
