import Foundation
import Testing
@testable import PrestoCVImporting

/// The readers take the work of a reading; a test of one reader reads with the budget of the standard limits, and
/// fails if that budget is not enough.
extension AnalysisWork {
    static var standard: AnalysisWork { AnalysisWork(budget: ImportLimits.standard.maximumAnalysisSteps) }
}

extension Findings {
    init(document: SourceDocument) {
        self.init(document: document, work: .standard)
    }
}

extension SectionSegmenter {
    static func sections(of document: SourceDocument) -> [Section] {
        var work = AnalysisWork.standard
        do {
            return try sections(of: document, work: &work)
        } catch {
            Issue.record("The sections were not read: \(error)")
            return []
        }
    }
}

// MARK: What a reading costs

/// The CPU time the calling thread spends in `work`, in seconds. A machine that is busy with other work, as the shared
/// ones are, makes a call last longer on the clock and not in CPU time: a bound in seconds on the clock is a bound on
/// the machine as much as on the code.
func cpuSeconds(of work: () -> Void) -> Double {
    func now() -> Double {
        var time = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
        return Double(time.tv_sec) + Double(time.tv_nsec) / 1_000_000_000
    }
    let start = now()
    work()
    return now() - start
}

/// Halfway between the ratio of linear growth, 4, and the ratio of quadratic growth, 16: a pass over the text costs
/// four times as much for four times the text, and a pass over the text for each of its parts sixteen times as much.
let linearGrowthBound = 8.0

/// How many times the steps for a quarter of `size` the steps for `size` are.
func growth(whole size: Int, steps: (Int) throws -> Int) rethrows -> Double {
    try Double(steps(size)) / Double(max(steps(size / 4), 1))
}

/// Expects the steps of a reading to grow with its text and not faster. Steps are the same at every run and on every
/// machine: this is the check for any work that something counts, an `AnalysisWork`, a `CountedText` or a
/// `CountedBound`. A reading takes a step for each part of its text at least: fewer steps say that the count is not
/// wired to the work, and a count that stands still passes for the best growth there is.
func expectLinear(
    _ what: String, whole size: Int, steps: (Int) throws -> Int, sourceLocation: SourceLocation = #_sourceLocation
) rethrows {
    let whole = try steps(size)
    let ratio = try growth(whole: size, steps: steps)
    #expect(whole >= size, "\(what): \(whole) steps for \(size) parts", sourceLocation: sourceLocation)
    #expect(
        ratio < linearGrowthBound, "\(what): \(ratio) times the steps of a quarter", sourceLocation: sourceLocation
    )
}

/// Expects the CPU time of a reading to grow with its text and not faster, for the readings whose work nothing counts:
/// seconds are only as steady as the machine. Each cost is the least of two runs, which leaves out what the first run
/// spends on tables built when they are first used. A reading that costs less than 50 milliseconds at the whole size is
/// cheap whichever way it grows, and its ratio is a ratio of noise.
func expectLinear(
    _ what: String, whole size: Int, seconds: (Int) -> Double, sourceLocation: SourceLocation = #_sourceLocation
) {
    let quarter = min(seconds(size / 4), seconds(size / 4))
    let whole = min(seconds(size), seconds(size))
    let ratio = whole / max(quarter, 0.000_001)
    #expect(
        whole < 0.05 || ratio < linearGrowthBound,
        "\(what): \(whole) s of CPU for the whole, \(ratio) times a quarter of it",
        sourceLocation: sourceLocation
    )
}
