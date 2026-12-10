import DiagnosticEvents
import Testing

/// The run's last phase as a sequence of what the app tells, with the counterexamples of #674 as rows. A row is a run:
/// how it starts, what is told in order, and the token the marker holds at the end.
@Suite("The run's phase ledger")
struct RunPhaseLedgerTests {
    /// What the app tells the ledger, in the order the main queue delivers it
    enum Step: Sendable {
        case told(RunPhase)
        /// The launch has settled and the app's real state is read
        case settled(RunPhase?)
    }

    struct Row: Sendable, CustomTestStringConvertible {
        let counterexample: String
        let startsInBackground: Bool
        let steps: [Step]
        /// The tokens the marker holds, one after the other, from the first write
        let written: [RunPhase]

        var testDescription: String { counterexample }
    }

    static let rows: [Row] = [
        Row(
            counterexample: "1 a quick background then active is told in order, so the run in use stays marked in use",
            startsInBackground: false, steps: [.told(.background), .told(.foreground)],
            written: [.launching, .background, .foreground]
        ),
        Row(
            counterexample: "1 a quick active then background leaves the background token",
            startsInBackground: false, steps: [.told(.foreground), .told(.background)],
            written: [.launching, .foreground, .background]
        ),
        Row(
            counterexample: "2 an active during the launch is kept, and the settled launch reads the same",
            startsInBackground: false, steps: [.told(.foreground), .settled(.foreground)],
            written: [.launching, .foreground]
        ),
        Row(
            counterexample: "2 an active during the launch is kept when the settled state is still inactive",
            startsInBackground: false, steps: [.told(.foreground), .settled(nil)],
            written: [.launching, .foreground]
        ),
        Row(
            counterexample: "3 a launch in the background never writes the foreground token",
            startsInBackground: true, steps: [.settled(.background)], written: [.background]
        ),
        Row(
            counterexample: "3 a prewarmed launch the person then opens is a run in use from then on",
            startsInBackground: true, steps: [.settled(.background), .told(.foreground)],
            written: [.background, .foreground]
        ),
        Row(
            counterexample: "4 an active queued behind the quit does not write the marker again",
            startsInBackground: false, steps: [.told(.foreground), .told(.ended), .told(.foreground), .settled(.foreground)],
            written: [.launching, .foreground, .ended]
        ),
        Row(
            counterexample: "4 a background queued behind the quit does not write it either",
            startsInBackground: false, steps: [.told(.ended), .told(.background)], written: [.launching, .ended]
        ),
        Row(
            counterexample: "5 a background launch is not marked as foreground before the app is ready",
            startsInBackground: true, steps: [], written: [.background]
        ),
        Row(
            counterexample: "6 background then active during the launch, with the app in use at ready: foreground",
            startsInBackground: false, steps: [.told(.background), .told(.foreground), .settled(.foreground)],
            written: [.launching, .background, .foreground]
        ),
        Row(
            counterexample: "6 a change missed before the observer existed is read from the app's state at ready",
            startsInBackground: false, steps: [.settled(.foreground)], written: [.launching, .foreground]
        ),
        Row(
            counterexample: "6 the app's state at ready wins over an older told phase",
            startsInBackground: false, steps: [.told(.background), .settled(.foreground)],
            written: [.launching, .background, .foreground]
        ),
        Row(
            counterexample: "7 a quit during the launch ends the run, and the settled launch cannot undo it",
            startsInBackground: false, steps: [.told(.ended), .settled(.foreground)], written: [.launching, .ended]
        ),
        Row(
            counterexample: "8 a quit with no window open is told by the app and ends the run",
            startsInBackground: false, steps: [.told(.foreground), .settled(.foreground), .told(.ended)],
            written: [.launching, .foreground, .ended]
        ),
        Row(
            counterexample: "a settled state that reads ended is no phase of a running app: it changes nothing",
            startsInBackground: false, steps: [.told(.foreground), .settled(.ended)], written: [.launching, .foreground]
        ),
        Row(
            counterexample: "inactive changes nothing: the token of the run stays",
            startsInBackground: false, steps: [.told(.foreground), .settled(nil), .settled(nil)],
            written: [.launching, .foreground]
        ),
        Row(
            counterexample: "a phase told twice is written once",
            startsInBackground: false, steps: [.told(.foreground), .told(.foreground)],
            written: [.launching, .foreground]
        ),
    ]

    @Test("Each counterexample ends with the token the reader needs", arguments: rows)
    func counterexamples(_ row: Row) {
        var ledger = RunPhaseLedger(startsInBackground: row.startsInBackground)
        var written = [ledger.current]
        for step in row.steps {
            switch step {
            case .told(let phase): ledger.told(phase)
            case .settled(let real): ledger.settled(real: real)
            }
            if written.last != ledger.current { written.append(ledger.current) }
        }
        #expect(written == row.written)
    }

    @Test("A launch can only be told by its start, never again")
    func launchingIsNotTold() {
        var ledger = RunPhaseLedger(startsInBackground: false)
        ledger.told(.foreground)
        ledger.told(.launching)
        #expect(ledger.current == .foreground)
    }

    @Test("A launch that starts in the background is marked background, any other starts launching")
    func start() {
        #expect(RunPhaseLedger(startsInBackground: true).current == .background)
        #expect(RunPhaseLedger(startsInBackground: false).current == .launching)
    }

    @Test("Settling with a phase that is neither foreground nor background changes nothing")
    func settlingWithOtherPhases() {
        var ledger = RunPhaseLedger(startsInBackground: false)
        ledger.settled(real: .launching)
        ledger.settled(real: .ended)
        #expect(ledger.current == .launching)
    }
}
