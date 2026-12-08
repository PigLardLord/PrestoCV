import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Foundation
import Observation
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

    @Test("the holder tells a composition that becomes ready in the background to rest")
    func holderInTheBackground() async throws {
        let paths = CompositionTests.paths()
        defer { try? FileManager.default.removeItem(at: paths.temporary) }
        let state = await Composition.make(CompositionTests.inputs(
            paths, compileRules: CompositionTests.counting(CompositionTests.CompileCounter())
        ))
        let holder = CompositionHolder(launch: { _ in state })
        holder.appMovedToBackground()

        holder.start()
        for await launching in Observations({ if case .launching = holder.phase { true } else { false } }) where !launching { break }

        #expect(!exists(paths))
    }
}
