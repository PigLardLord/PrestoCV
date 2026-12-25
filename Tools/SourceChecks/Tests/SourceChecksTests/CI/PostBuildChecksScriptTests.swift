import Foundation
import Testing

// MARK: - Post-Build Checks Script Tests

/// `ci_scripts/ci_post_xcodebuild.sh` runs the checks that do not depend on each other side by side. These tests run a
/// copy of it in a folder of its own, where every step is a stand-in that prints its name and fails when the test says so.
@Suite("ci_post_xcodebuild.sh")
struct PostBuildChecksScriptTests {

    /// The steps of `build-for-testing`, in the order the script lists them (and prints their logs). LOGS is the script's
    /// own folder for the logs.
    static let steps = [
        "ROOT/Tools/check-toolchain.sh",
        "swift build --build-tests --package-path ROOT/CVPDFExporter",
        "swift test --package-path ROOT/DiagnosticLogging",
        "swift test --package-path ROOT/DiagnosticTrace",
        "swift test --package-path ROOT/PrestoCVCore",
        "swift test --package-path ROOT/CVGeneratorAI",
        "swift test --package-path ROOT/Tools/SourceChecks",
        "ROOT/Tools/ArchitectureCheck/check.sh",
        "ROOT/Tools/ArchitectureCheck/selftest.sh",
        "ROOT/Tools/Release/check-archive-selftest.sh",
        "ROOT/Tools/Release/store-screenshots-selftest.sh",
        "ROOT/Tools/Release/compose-store-screenshots-selftest.sh",
        "ROOT/Tools/ScreenWalk/selftest.sh",
        "swift test --package-path ROOT/PrestoCVApp",
        "xcodebuild build -project ROOT/PrestoCV.xcodeproj -scheme PrestoCV -destination generic/platform=macOS -derivedDataPath LOGS/mac-build CODE_SIGNING_ALLOWED=NO -quiet",
        "swift build --package-path ROOT/CVPDFExporterExamples",
        "swift test --skip-build --package-path ROOT/CVPDFExporter",
    ]
    /// More than any run of the script prints with the stand-ins (a few KB), in bytes.
    static let outputLimit = 1_000_000
    /// The exporter's tests, which run alone once every other step has ended.
    static let lone = steps[steps.count - 1]
    /// The steps of `archive`, in the order the script lists them: the archive's own checks, then the trade forms it
    /// holds (#873): the tests of `TradeCVs` hold the sources' forms to `approved.json`, and the last step holds the
    /// archive's forms to the sources'.
    static let archiveSteps = [
        "ROOT/Tools/Release/check-archive.sh ARCHIVE",
        "swift test --package-path ROOT/TradeCVs",
        "ROOT/Tools/Release/check-archive-trade-forms.sh ARCHIVE",
    ]

    @Test("With every step passing, every step runs and none is counted as failed")
    func everyStepPasses() throws {
        let run = try Self.run(action: "build-for-testing", failing: [])

        #expect(run.status == 0, "failed: \(run.output)")
        #expect(run.lines.contains("ci_post_xcodebuild: build-for-testing ran \(Self.steps.count) steps, 0 failed"))
        #expect(!run.output.contains("ci_post_xcodebuild: FAILED"))
    }

    @Test("A failing step fails the script, is named, and is counted; the others still run", arguments: steps.indices)
    func aFailingStepFailsTheScript(index: Int) throws {
        let name = Self.steps[index]
        let run = try Self.run(action: "build-for-testing", failing: [name])

        #expect(run.status == 1, "exit \(run.status): \(run.output)")
        #expect(run.lines.contains("ci_post_xcodebuild: build-for-testing ran \(Self.steps.count) steps, 1 failed"))
        #expect(run.failedNames == [name])
        for other in Self.steps where other != name { #expect(run.output.contains("ran: \(other)"), "\(other) did not run") }
    }

    @Test("Several failing steps are all counted")
    func severalFailures() throws {
        let failing = [Self.steps[0], Self.steps[7], Self.steps[13]]
        let run = try Self.run(action: "build-for-testing", failing: failing)

        #expect(run.status == 1)
        #expect(run.lines.contains("ci_post_xcodebuild: build-for-testing ran \(Self.steps.count) steps, 3 failed"))
        #expect(run.failedNames == failing)
    }

    @Test("The independent steps are running at the same time")
    func stepsRunSideBySide() throws {
        // The first six stand-ins wait until all six have started: a script that ran them one by one never gets there.
        let run = try Self.run(action: "build-for-testing", failing: [], rendezvous: true)

        #expect(run.status == 0, "the steps did not overlap: \(run.output)")
    }

    @Test("At most CI_POST_XCODEBUILD_JOBS steps run at a time, and every step still runs")
    func limitedJobs() throws {
        let run = try Self.run(action: "build-for-testing", failing: [], jobs: "2", pause: "0.2")

        #expect(run.status == 0, Comment(rawValue: run.output))
        #expect(run.lines.contains("ci_post_xcodebuild: build-for-testing ran \(Self.steps.count) steps, 0 failed"))
        #expect(run.maxRunning == 2, "most at a time: \(run.maxRunning)")
    }

    @Test("A limit that is not a whole number from 1 to 999 is refused before any step runs", arguments: ["0", "-1", "abc", "2x", "1.5", "08", "1000", "999999999999999999999999999999999999"])
    func invalidLimit(limit: String) throws {
        let run = try Self.run(action: "build-for-testing", failing: [], jobs: limit)

        #expect(run.status == 2, "exit \(run.status): \(run.output)")
        #expect(run.output.contains("CI_POST_XCODEBUILD_JOBS is '\(limit)'"))
        #expect(run.started.isEmpty)
    }

    @Test("The logs come out in the order of the steps, whichever step ends first")
    func logsInStableOrder() throws {
        let run = try Self.run(action: "build-for-testing", failing: [], slow: Self.steps[0])
        let positions = Self.steps.map { run.output.range(of: "ran: \($0)")?.lowerBound }

        #expect(positions.allSatisfy { $0 != nil })
        let found = positions.compactMap { $0 }
        #expect(found == found.sorted())
    }

    @Test("The architecture self-test runs after the check that builds the checker")
    func selfTestFollowsTheCheck() throws {
        let run = try Self.run(action: "build-for-testing", failing: [])

        #expect(run.status == 0)
        let check = run.started.firstIndex(of: "ROOT/Tools/ArchitectureCheck/check.sh")
        let selfTest = run.started.firstIndex(of: "ROOT/Tools/ArchitectureCheck/selftest.sh")
        #expect(check != nil && selfTest != nil && check! < selfTest!, "order: \(run.started)")
    }

    @Test("The exporter's tests start only once every other step has ended")
    func theExporterTestsRunAlone() throws {
        // The last step listed before them ends late: run beside the others, the exporter's tests would start before it ends.
        let run = try Self.run(action: "build-for-testing", failing: [], slow: Self.steps[Self.steps.count - 2], slowFor: "2")
        let start = run.events.firstIndex(of: "start \(Self.lone)")
        let lastEnd = run.events.lastIndex { $0.hasPrefix("end ") && $0 != "end \(Self.lone)" }

        #expect(run.status == 0, Comment(rawValue: run.output))
        #expect(start != nil && lastEnd != nil && lastEnd! < start!, "events: \(run.events)")
    }

    @Test("After an archive its checks run, those of the trade forms it holds among them, and none fails")
    func archive() throws {
        let run = try Self.run(action: "archive", failing: [])

        #expect(run.status == 0, Comment(rawValue: run.output))
        #expect(run.started.sorted() == Self.archiveSteps.sorted())
        #expect(run.lines.contains("ci_post_xcodebuild: archive ran \(Self.archiveSteps.count) steps, 0 failed"))
        #expect(run.failedNames.isEmpty)
    }

    @Test("After an archive a failing check fails the script and is named; the others still run",
          arguments: archiveSteps)
    func aFailingArchiveCheck(name: String) throws {
        let run = try Self.run(action: "archive", failing: [name])

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.lines.contains("ci_post_xcodebuild: archive ran \(Self.archiveSteps.count) steps, 1 failed"))
        #expect(run.failedNames == [name])
        for other in Self.archiveSteps where other != name {
            #expect(run.output.contains("ran: \(other)"), "\(other) did not run")
        }
    }

    @Test("When xcodebuild failed there is nothing to check, and the script passes")
    func xcodebuildFailed() throws {
        let run = try Self.run(action: "build-for-testing", failing: Self.steps, xcodebuildExitCode: "65")

        #expect(run.status == 0)
        #expect(!run.output.contains("ran:"))
    }

    @Test("A stop from outside ends the steps still running with what they started, prints every log, and fails",
          arguments: [(SIGTERM, Int32(143), "SIGTERM"), (SIGINT, Int32(130), "SIGINT"), (SIGHUP, Int32(129), "SIGHUP")])
    func aStopFromOutside(signal: Int32, status: Int32, name: String) throws {
        // A step that runs beside the others hangs: the stop comes before the exporter's tests start, and they never do.
        let hung = Self.steps[4]
        let run = try Self.run(action: "build-for-testing", failing: [], hang: hung, stopWith: signal, whenEnded: Self.steps.count - 2)

        #expect(run.status == status, "output: \(run.output)")
        #expect(run.lines.first == "ci_post_xcodebuild: stopped by \(name); the steps still running are ended")
        #expect(run.lines.contains("== FAILED (did not end), ? s: \(hung)"))
        #expect(run.failedNames == [hung])
        for step in Self.steps where step != hung && step != Self.lone {
            #expect(run.lines.contains("ran: \(step)"), "no log of \(step)")
        }
        #expect(!run.started.contains(Self.lone), "the exporter's tests started after the stop")
        #expect(run.lines.contains("ci_post_xcodebuild: build-for-testing ran \(Self.steps.count - 1) steps, 1 failed"))
        #expect(run.hungPids.count == 2, "the hung step and its child did not record their pids")
        #expect(run.hungRunningAtEnd.isEmpty, "processes of the hung step still ran when the script ended")
    }

    @Test("The script never runs a bare wait: one run by a stop spun, printing without end, on Linux with bash 5.3")
    func noBareWait() throws {
        let script = try String(contentsOf: Repository.root.appendingPathComponent("ci_scripts/ci_post_xcodebuild.sh"), encoding: .utf8)
        let bare = script.components(separatedBy: "\n").enumerated().filter { _, line in
            let code = line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
            // Each wait on the line must name its pid: `wait "$pid"; wait` still has a bare one.
            let words = code.split(whereSeparator: { " \t;&|(){}".contains($0) })
            return words.indices.contains { words[$0] == "wait" && !($0 + 1 < words.count && words[$0 + 1].hasPrefix("\"")) }
        }.map { "line \($0.offset + 1): \($0.element)" }

        #expect(bare.isEmpty, "bare wait: \(bare)")
    }

    @Test("A step that ignores the stop is killed, and a second stop while the steps end changes nothing")
    func aStepThatIgnoresTheStop() throws {
        let hung = Self.steps[4]
        let run = try Self.run(
            action: "build-for-testing", failing: [], hang: hung, deaf: true, stopWith: SIGTERM, whenEnded: Self.steps.count - 2, again: 1
        )

        #expect(run.status == 143, "output: \(run.output)")
        #expect(run.lines.filter { $0.contains("stopped by") } == ["ci_post_xcodebuild: stopped by SIGTERM; the steps still running are ended"])
        #expect(run.lines.contains("== FAILED (did not end), ? s: \(hung)"))
        #expect(run.failedNames == [hung])
        for step in Self.steps where step != hung && step != Self.lone {
            #expect(run.lines.contains("ran: \(step)"), "no log of \(step)")
        }
        #expect(run.lines.contains("ci_post_xcodebuild: build-for-testing ran \(Self.steps.count - 1) steps, 1 failed"))
        #expect(run.hungPids.count == 2, "the hung step and its child did not record their pids")
        #expect(run.hungRunningAtEnd.isEmpty, "processes of the hung step still ran when the script ended")
    }

    @Test("A stop while the exporter's tests run ends them, and every other log is printed")
    func aStopWhileTheExporterTestsRun() throws {
        let run = try Self.run(action: "build-for-testing", failing: [], hang: Self.lone, stopWith: SIGTERM)

        #expect(run.status == 143, "output: \(run.output)")
        #expect(run.lines.contains("== FAILED (did not end), ? s: \(Self.lone)"))
        #expect(run.failedNames == [Self.lone])
        for step in Self.steps where step != Self.lone {
            #expect(run.lines.contains("ran: \(step)"), "no log of \(step)")
        }
        #expect(run.lines.contains("ci_post_xcodebuild: build-for-testing ran \(Self.steps.count) steps, 1 failed"))
        #expect(run.hungPids.count == 2, "the hung step and its child did not record their pids")
        #expect(run.hungRunningAtEnd.isEmpty, "processes of the exporter's tests still ran when the script ended")
    }

    @Test("KILL goes only to a pid whose process started when the stopped one did: a pid taken by a new process is left alone")
    func aReusedPidIsNotKilled() throws {
        // A `ps` that reports a new start time for every pid after the first time it is asked, as if each pid of the steps
        // now belonged to a new process. The steps ignore the TERM, so only a KILL would end them.
        let hung = Self.steps[4]
        let run = try Self.run(
            action: "build-for-testing", failing: [], hang: hung, deaf: true, stopWith: SIGTERM, whenEnded: Self.steps.count - 2,
            reusedPids: true
        )

        #expect(run.status == 143, "output: \(run.output)")
        #expect(run.failedNames == [hung])
        #expect(run.hungPids.count == 2, "the hung step and its child did not record their pids")
        #expect(run.hungRunningAtEnd.count == 2, "a process whose pid had a new start time was killed")
    }

    @Test("A file written for a test can be run the moment it is made, whatever else starts processes meanwhile")
    func aStandInRunsAtOnce() throws {
        // Another test starts a process while this one has a file open for writing: the process it starts holds the open
        // file until it execs, and running the file then fails with "Text file busy" (exit 126). The helper every test uses
        // to write an executable is driven directly, so every call site is covered by construction.
        let fileManager = FileManager.default
        let hammers = (0..<16).map { _ in Hammer() }
        defer { hammers.forEach { $0.stop() } }
        var refused: [String] = []
        for round in 0..<120 {
            let folder = fileManager.temporaryDirectory.appendingPathComponent("stand-in-\(UUID().uuidString)")
            defer { try? fileManager.removeItem(at: folder) }
            let file = folder.appendingPathComponent("bin/tool")
            try ExecutableFile.write("#!/bin/sh\necho ran\n", to: file)
            let process = Process()
            process.executableURL = file
            process.environment = ["PATH": "/usr/bin:/bin", "LC_ALL": "C"]
            let output = Pipe()
            process.standardOutput = output
            process.standardError = output
            try process.run()
            let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            if !text.contains("ran") { refused.append("round \(round): \(text.trimmingCharacters(in: .whitespacesAndNewlines))") }
        }
        #expect(refused.isEmpty, "files that did not run: \(refused.prefix(3))")
    }

    /// Starts processes one after the other on a thread of its own, as the other tests do, until stopped.
    final class Hammer: @unchecked Sendable {
        private let lock = NSLock()
        private var running = true
        private let finished = DispatchSemaphore(value: 0)

        init() {
            Thread.detachNewThread { [self] in
                while isRunning {
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: "/usr/bin/true")
                    try? process.run()
                    process.waitUntilExit()
                }
                finished.signal()
            }
        }

        private var isRunning: Bool { lock.withLock { running } }

        func stop() {
            lock.withLock { running = false }
            finished.wait()
        }
    }

    // MARK: Running the script

    struct Run {
        let status: Int32
        let output: String
        /// The names of the steps, in the order they started.
        let started: [String]
        /// The most steps that were running at the same time.
        let maxRunning: Int
        /// `start <name>` and `end <name>` for each step, in the order they happened.
        let events: [String]
        /// The step that hung and the process it started, when the run had one.
        var hungPids: [Int32] = []
        /// Those of `hungPids` still running when the script ended.
        var hungRunningAtEnd: [Int32] = []

        var lines: [String] { output.components(separatedBy: "\n") }
        /// What the `ci_post_xcodebuild: FAILED:` lines name.
        var failedNames: [String] {
            let prefix = "ci_post_xcodebuild: FAILED: "
            return lines.compactMap { $0.hasPrefix(prefix) ? String($0.dropFirst(prefix.count)) : nil }
        }
    }

    /// The stand-in for every step: records its name (the folder written ROOT) in `started`, prints `ran: <name>`, and fails
    /// when the name is a line of the `failing` file. With RENDEZVOUS it waits, for at most 20 s, until six have started; PAUSE
    /// is the seconds it stays running; the step named in SLOW ends SLOW_FOR seconds late (0.5 when unset); the step named in
    /// HANG starts a process and waits for it, and both write their pids; with DEAF both ignore SIGTERM, SIGINT and SIGHUP.
    /// `events` has a line `start <name>` and a line `end <name>` for each step.
    static let standIn = """
    #!/bin/bash
    case "$(basename "$0")" in swift|xcodebuild) name="$(basename "$0") $*" ;; *) name="$0 $*" ;; esac
    name="${name//$FOLDER/ROOT}"; name="${name% }"
    name="$(echo "$name" | sed -E 's#ROOT/tmp\\.[A-Za-z0-9]+#LOGS#')"
    echo "$name" >> "$FOLDER/started"
    echo "start $name" >> "$FOLDER/events"
    if [ -n "${RENDEZVOUS:-}" ]; then
      while [ "$(wc -l < "$FOLDER/started")" -lt 6 ] && [ "$SECONDS" -lt 20 ]; do sleep 0.05; done
      [ "$(wc -l < "$FOLDER/started")" -ge 6 ] || { echo "no overlap"; exit 99; }
    fi
    if [ -n "${PAUSE:-}" ]; then sleep "$PAUSE"; fi
    if [ "$name" = "${SLOW:-}" ]; then sleep "${SLOW_FOR:-0.5}"; fi
    if [ "$name" = "${HANG:-}" ]; then
      if [ -n "${DEAF:-}" ]; then trap '' TERM INT HUP; fi
      sleep 60 &
      echo "$$ $!" > "$FOLDER/hung.tmp"; mv "$FOLDER/hung.tmp" "$FOLDER/hung"
      wait
    fi
    echo "ran: $name"
    echo "end $name" >> "$FOLDER/events"
    ! grep -qxF "$name" "$FOLDER/failing"
    """

    /// A `ps` that answers as the system's does, except for the start time of a process (`-o lstart= -p <pid>`): from the
    /// second time a pid is asked about, it reports another time, as for a process that took the pid over.
    static let reusedPidsPs = """
    #!/bin/bash
    if [ "$1 $2 $3" = "-o lstart= -p" ]; then
      if [ -e "$FOLDER/lstart-$4" ]; then echo "Thu Jan  1 00:00:00 1970"; exit 0; fi
      : > "$FOLDER/lstart-$4"
    fi
    exec env PATH=/usr/bin:/bin ps "$@"
    """

    /// The stub names, relative to a folder: every step the script runs, and the tools it finds first in `bin`.
    static let stubs = [
        "bin/swift", "bin/xcodebuild", "Tools/check-toolchain.sh", "Tools/Release/store-screenshots-selftest.sh",
        "Tools/Release/compose-store-screenshots-selftest.sh", "Tools/ArchitectureCheck/check.sh", "Tools/ArchitectureCheck/selftest.sh",
        "Tools/Release/check-archive-selftest.sh", "Tools/Release/check-archive.sh", "Tools/ScreenWalk/selftest.sh",
        "Tools/Release/check-archive-trade-forms.sh",
    ]

    /// Puts the stand-ins in the folder, executable, written by `ExecutableFile` (this process never has an executable open
    /// for writing); the other stubs are links to the first.
    static func makeStandIns(in folder: URL, reusedPids: Bool) throws {
        let first = folder.appendingPathComponent(stubs[0])
        try ExecutableFile.write(standIn, to: first)
        for stub in stubs.dropFirst() {
            try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent(stub), withDestinationURL: first)
        }
        if reusedPids {
            try ExecutableFile.write(reusedPidsPs, to: folder.appendingPathComponent("bin/ps"))
        }
    }

    static func run(
        action: String,
        failing: [String],
        rendezvous: Bool = false,
        slow: String = "",
        slowFor: String = "",
        jobs: String = "",
        pause: String = "",
        xcodebuildExitCode: String = "0",
        hang: String = "",
        deaf: Bool = false,
        stopWith signal: Int32? = nil,
        whenEnded: Int? = nil,
        again: TimeInterval? = nil,
        reusedPids: Bool = false
    ) throws -> Run {
        let fileManager = FileManager.default
        let folder = fileManager.temporaryDirectory.appendingPathComponent("post-build-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: folder) }
        for directory in ["ci_scripts", "Tools/ArchitectureCheck", "Tools/Release", "Tools/ScreenWalk", "bin"] {
            try fileManager.createDirectory(at: folder.appendingPathComponent(directory), withIntermediateDirectories: true)
        }
        let script = folder.appendingPathComponent("ci_scripts/ci_post_xcodebuild.sh")
        try fileManager.copyItem(at: Repository.root.appendingPathComponent("ci_scripts/ci_post_xcodebuild.sh"), to: script)

        try makeStandIns(in: folder, reusedPids: reusedPids)
        try (failing.joined(separator: "\n") + "\n").write(to: folder.appendingPathComponent("failing"), atomically: true, encoding: .utf8)
        try "".write(to: folder.appendingPathComponent("started"), atomically: true, encoding: .utf8)

        var environment = [
            "PATH": "\(folder.appendingPathComponent("bin").path):/usr/bin:/bin", "LC_ALL": "C", "FOLDER": folder.path,
            "TMPDIR": folder.path, "CI_XCODEBUILD_ACTION": action, "CI_XCODEBUILD_EXIT_CODE": xcodebuildExitCode,
            "CI_ARCHIVE_PATH": "ARCHIVE",
        ]
        if rendezvous { environment["RENDEZVOUS"] = "1" }
        if !jobs.isEmpty { environment["CI_POST_XCODEBUILD_JOBS"] = jobs }
        if !pause.isEmpty { environment["PAUSE"] = pause }
        if !slow.isEmpty { environment["SLOW"] = slow }
        if !slowFor.isEmpty { environment["SLOW_FOR"] = slowFor }
        if !hang.isEmpty { environment["HANG"] = hang }
        if deaf { environment["DEAF"] = "1" }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["bash", script.path]
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try Self.start(process)
        if let signal {
            // The signal goes once `whenEnded` steps (all but the hung one when unset) have ended, which the script records with
            // their exit codes, and the hung one has started its process; or after 30 s.
            let ended = whenEnded ?? steps.count - 1
            let deadline = Date().addingTimeInterval(30)
            while Date() < deadline {
                if Self.endedSteps(in: folder) == ended, fileManager.fileExists(atPath: folder.appendingPathComponent("hung").path) { break }
                Thread.sleep(forTimeInterval: 0.05)
            }
            kill(process.processIdentifier, signal)
            // With `again`, the same signal goes a second time that many seconds later, while the steps are being ended.
            if let again {
                Thread.sleep(forTimeInterval: again)
                kill(process.processIdentifier, signal)
            }
        }
        // The output ends when the script does (the steps write to their logs), so the hung step's processes are checked
        // then: waitUntilExit returns only once they have ended too (seen on Linux: 60 s with the step left running).
        // A script that prints without end (seen on Linux: 1.7 GB in 60 s) is stopped at a size no real run reaches, so that it
        // fails this test on a value instead of filling the memory.
        var data = Data()
        var flooded = false
        while case let chunk = output.fileHandleForReading.availableData, !chunk.isEmpty {
            data.append(chunk)
            if data.count > Self.outputLimit {
                flooded = true
                kill(process.processIdentifier, SIGKILL)
                break
            }
        }
        #expect(!flooded, "the script printed more than \(Self.outputLimit) bytes, beginning: \(String(decoding: data.prefix(300), as: UTF8.self))")
        let hungPids = ((try? String(contentsOf: folder.appendingPathComponent("hung"), encoding: .utf8)) ?? "")
            .split(whereSeparator: \.isWhitespace).compactMap { Int32($0) }
        let hungRunningAtEnd = hungPids.filter { Self.isRunning($0, within: 1) }
        // Those that still run are this test's own, just checked: they are ended here, so that none outlives the test.
        for pid in hungRunningAtEnd { kill(pid, SIGKILL) }
        process.waitUntilExit()
        let started = (try? String(contentsOf: folder.appendingPathComponent("started"), encoding: .utf8))?
            .components(separatedBy: "\n").filter { !$0.isEmpty } ?? []
        let text = String(decoding: data, as: UTF8.self).replacingOccurrences(of: folder.path, with: "ROOT")
            .replacingOccurrences(of: #"ROOT/tmp\.[A-Za-z0-9]+"#, with: "LOGS", options: .regularExpression)
        let events = ((try? String(contentsOf: folder.appendingPathComponent("events"), encoding: .utf8)) ?? "")
            .components(separatedBy: "\n").filter { !$0.isEmpty }
        var running = 0, most = 0
        for event in events {
            running += event.hasPrefix("start ") ? 1 : -1
            most = max(most, running)
        }
        return Run(status: process.terminationStatus, output: text, started: started, maxRunning: most, events: events,
                   hungPids: hungPids, hungRunningAtEnd: hungRunningAtEnd)
    }

    /// How many steps have ended: the script writes each one's exit code to `<id>.rc` in its folder for the logs, which is
    /// the only `tmp.*` folder in the test's.
    static func endedSteps(in folder: URL) -> Int {
        let fileManager = FileManager.default
        let logs = ((try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasPrefix("tmp.") }
        guard logs.count == 1 else { return 0 }
        let files = (try? fileManager.contentsOfDirectory(atPath: folder.appendingPathComponent(logs[0]).path)) ?? []
        return files.filter { $0.hasSuffix(".rc") }.count
    }

    /// Starts the process with SIGTERM, SIGINT and SIGHUP unblocked. The tests run on threads that block most signals, and on
    /// Linux the child inherits the mask of the thread that starts it: the script would never see a stop from outside.
    static func start(_ process: Process) throws {
        var stops = sigset_t()
        var previous = sigset_t()
        sigemptyset(&stops)
        for stop in [SIGTERM, SIGINT, SIGHUP] { sigaddset(&stops, stop) }
        pthread_sigmask(SIG_UNBLOCK, &stops, &previous)
        defer { pthread_sigmask(SIG_SETMASK, &previous, nil) }
        try process.run()
    }

    /// Whether the process still runs after `seconds`: a process that is gone, or ended and not yet reaped, does not.
    static func isRunning(_ pid: Int32, within seconds: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        repeat {
            let ps = Process()
            ps.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            ps.arguments = ["ps", "-o", "stat=", "-p", String(pid)]
            let output = Pipe()
            ps.standardOutput = output
            ps.standardError = FileHandle.nullDevice
            guard (try? ps.run()) != nil else { return true }
            let state = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            ps.waitUntilExit()
            if state.isEmpty || state.hasPrefix("Z") { return false }
            Thread.sleep(forTimeInterval: 0.1)
        } while Date() < deadline
        return true
    }
}
