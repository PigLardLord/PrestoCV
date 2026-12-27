import Observation
import PrestoCVWorkflowPorts

/// When to ask for a rating with the system's own window (#842): from the second PDF saved or sent, once per version of
/// the app. The view asks the system each time `asks` changes; the system decides whether its window appears.
@MainActor
@Observable
public final class RatingViewModel {

    /// Counts the requests, so that each one is a new value.
    public private(set) var asks = 0
    @ObservationIgnored private var taken = 0
    /// Set once this run asked, for a record that could not be written.
    @ObservationIgnored private var askedInThisRun = false

    @ObservationIgnored private let records: any RatingRecordKeeping
    @ObservationIgnored private let version: String
    @ObservationIgnored private let pause: () async throws -> Void
    /// The last PDF being counted: each one waits for the one before, so that two never read the same record.
    @ObservationIgnored private var counting: Task<Void, Never>?

    /// - Parameters:
    ///   - records: Keeps the count of the PDFs and the version that asked.
    ///   - version: The version of the app that runs.
    ///   - clock: The clock the pause is measured on.
    ///   - pause: How long after a PDF the request is made, so that the share sheet has closed.
    public init(records: any RatingRecordKeeping, version: String, clock: any Clock<Duration>, pause: Duration) {
        self.records = records
        self.version = version
        self.pause = { try await clock.sleep(for: pause) }
    }

    /// True for one caller after each request: with several windows open, the system is asked once.
    public func takeAsk() -> Bool {
        guard taken < asks else { return false }
        taken = asks
        return true
    }

    /// A PDF was saved or sent.
    public func pdfShared() {
        let before = counting
        counting = Task {
            await before?.value
            await count()
        }
    }

    /// The first PDF never asks: a person has finished something twice by then.
    private static let fewestPDFs = 2

    private func count() async {
        var record = await records.record()
        record.sharedPDFs += 1
        let asksNow = record.sharedPDFs >= Self.fewestPDFs && record.askedVersion != version && !askedInThisRun
        if asksNow {
            record.askedVersion = version
            askedInThisRun = true
        }
        await records.keep(record)
        guard asksNow else { return }
        do {
            try await pause()
        } catch {
            return
        }
        asks += 1
    }

    /// Returns once the PDFs told of so far are counted and their request, if any, is made.
    func settled() async {
        await counting?.value
    }
}
