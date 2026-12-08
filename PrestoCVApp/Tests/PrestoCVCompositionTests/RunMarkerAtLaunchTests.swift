import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Foundation
import Observation
import Synchronization
import Testing
@testable import PrestoCVComposition

/// How a launch tells the run before it ended (#671): its mark, kept in the support folder, is there at the next launch
/// only when the app was cut off in the foreground.
@MainActor
@Suite("The mark of a run at launch")
struct RunMarkerAtLaunchTests {
    private static func launch(_ paths: AppPaths, log: RecordingLogger) async throws -> Composition {
        let compile = CompositionTests.counting(CompositionTests.CompileCounter())
        return try CompositionTests.ready(await Composition.make(CompositionTests.inputs(paths, log: log, compileRules: compile)))
    }

    private func exists(_ paths: AppPaths) -> Bool { FileManager.default.fileExists(atPath: paths.runMarker.path) }

    @Test("a first launch tells nothing, and marks its run in the support folder")
    func firstLaunch() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let log = RecordingLogger()

        let run = try await Self.launch(paths, log: log)

        #expect(log.entry("launch.previousEndedUnclean") == nil)
        #expect(exists(paths))
        #expect(paths.runMarker.deletingLastPathComponent() == paths.root.appendingPathComponent("Support", isDirectory: true))
        withExtendedLifetime(run) {}
    }

    @Test("a launch after a run that was cut off in the foreground logs a notice, and only one")
    func cutOff() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let first = try await Self.launch(paths, log: RecordingLogger())
        let log = RecordingLogger()

        let second = try await Self.launch(paths, log: log)

        let entry = try #require(log.entry("launch.previousEndedUnclean"))
        #expect(entry.level == .notice)
        #expect(entry.category == LogCategory("launch"))
        #expect(entry.fields.isEmpty)
        withExtendedLifetime((first, second)) {}
    }

    @Test("a launch after a run that moved to the background tells nothing, even when the system ended it there")
    func movedToTheBackground() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let first = try await Self.launch(paths, log: RecordingLogger())
        await first.appMovedToBackground()
        #expect(!exists(paths))
        let log = RecordingLogger()

        let second = try await Self.launch(paths, log: log)

        #expect(log.entry("launch.previousEndedUnclean") == nil)
        withExtendedLifetime((first, second)) {}
    }

    @Test("a run that comes back to the foreground is marked again, so that a crash after it is told")
    func backAgain() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let first = try await Self.launch(paths, log: RecordingLogger())
        await first.appMovedToBackground()
        await first.appBecameActive()
        let log = RecordingLogger()

        let second = try await Self.launch(paths, log: log)

        #expect(log.entry("launch.previousEndedUnclean") != nil)
        withExtendedLifetime((first, second)) {}
    }

    @Test("a run that ends, as macOS says when the app quits, leaves no mark")
    func ends() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let first = try await Self.launch(paths, log: RecordingLogger())

        first.appEnds()

        #expect(!exists(paths))
    }

    @Test("a launch that fails leaves no mark, so its retry is no crash")
    func failedLaunch() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let log = RecordingLogger()

        let state = await Composition.make(CompositionTests.inputs(paths, log: log, compileRules: CompositionTests.failing))
        let retry = try await Self.launch(paths, log: log)

        guard case .failed = state else { Issue.record("expected a failed launch"); return }
        #expect(log.entry("launch.previousEndedUnclean") == nil)
        withExtendedLifetime(retry) {}
    }

    /// A holder over a launch that is ready, the composition's marker and the folder to clean.
    private func readyHolder(_ paths: AppPaths) async -> CompositionHolder {
        let state = await Composition.make(CompositionTests.inputs(
            paths, compileRules: CompositionTests.counting(CompositionTests.CompileCounter())
        ))
        return CompositionHolder(launch: { _ in state })
    }

    private func started(_ holder: CompositionHolder) async {
        holder.start()
        for await launching in Observations({ if case .launching = holder.phase { true } else { false } }) where !launching { break }
        await holder.phasesApplied()
    }

    @Test("an app that launched in the background, and was told so before it was ready, rests once ready")
    func holderInTheBackground() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let holder = await readyHolder(paths)
        holder.appMovedToBackground()

        await started(holder)

        #expect(!exists(paths))
    }

    @Test("a background and a return to the foreground that follow at once leave the run marked")
    func backgroundThenActive() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let holder = await readyHolder(paths)
        await started(holder)

        holder.appMovedToBackground()
        holder.appBecameActive()
        await holder.phasesApplied()

        #expect(exists(paths))
    }

    @Test("a return to the foreground and a background that follow at once leave no mark")
    func activeThenBackground() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let holder = await readyHolder(paths)
        await started(holder)

        holder.appBecameActive()
        holder.appMovedToBackground()
        await holder.phasesApplied()

        #expect(!exists(paths))
    }

    @Test("a return to the foreground told while the launch finishes marks the run, as a change after it does")
    func activeDuringLaunch() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let holder = await readyHolder(paths)
        holder.appMovedToBackground()
        holder.appBecameActive()

        await started(holder)

        #expect(exists(paths))
    }

    @Test("a return to the foreground still queued when the app ends leaves no mark")
    func endAfterQueuedActive() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let holder = await readyHolder(paths)
        await started(holder)

        holder.appMovedToBackground()
        holder.appBecameActive()
        holder.appEnds()
        await holder.phasesApplied()

        #expect(!exists(paths))
    }

    @Test("a launch the system makes in the background never marks the run, and still reads the run before it")
    func backgroundLaunch() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let first = try await Self.launch(paths, log: RecordingLogger())
        let settlement = TraceSettlement()
        settlement.setInForeground(false)
        let log = RecordingLogger()
        let compile = CompositionTests.counting(CompositionTests.CompileCounter())

        let second = try CompositionTests.ready(await Composition.make(
            CompositionTests.inputs(paths, settlement: settlement, log: log, compileRules: compile)
        ))

        #expect(log.entry("launch.previousEndedUnclean") != nil)
        #expect(!exists(paths))
        withExtendedLifetime((first, second)) {}
    }

    @Test("the sequencer applies the changes in the order sent, though the first is slow")
    func sequencerOrder() async {
        let applied = Mutex<[Bool]>([])
        let sequencer = PhaseSequencer { isActive in
            if !isActive { try? await Task.sleep(for: .milliseconds(100)) }   // the first change takes longer than the next
            applied.withLock { $0.append(isActive) }
        }

        sequencer.send(isActive: false)
        sequencer.send(isActive: true)
        await sequencer.settled()

        #expect(applied.withLock { $0 } == [false, true])
    }

    @Test("the sequencer applies one change at a time")
    func sequencerOneAtATime() async {
        let running = Mutex(0), overlapped = Mutex(false)
        let sequencer = PhaseSequencer { _ in
            if running.withLock({ $0 += 1; return $0 }) > 1 { overlapped.withLock { $0 = true } }
            await Task.yield()
            running.withLock { $0 -= 1 }
        }

        for index in 0..<20 { sequencer.send(isActive: index.isMultiple(of: 2)) }
        await sequencer.settled()

        #expect(!overlapped.withLock { $0 })
    }
}
