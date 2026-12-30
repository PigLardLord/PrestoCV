#if os(iOS)
@testable import PrestoCV
import SwiftUI
import Testing

/// The coach before the other ways to start (#719), in every install.
@MainActor
@Suite("The coach leads the ways to start", .keyboardToItself)
struct CoachStartViewTests {
    private let coach = String(localized: "start.coach")
    private let importing = String(localized: "start.import")
    private let examples = String(localized: "start.examples")
    private let blank = String(localized: "start.blank")

    @Test("The welcome reads the coach first, with its line, then the import, the examples and an empty CV")
    func welcome() async throws {
        try await ShellInProcess.show([]) { app in
            try await app.screen.wait(for: examples)
            expectOrder(in: app.screen)
        }
    }

    @Test("The sheet of + reads the coach first")
    func sheet() async throws {
        try await ShellInProcess.show([.foreman]) { app in
            try await app.screen.wait(for: "Site Foreman")
            try app.screen.tap(String(localized: "shell.add"))
            try await app.screen.wait(for: examples)
            expectOrder(in: app.screen)
        }
    }

    @Test("An App Store install, and one whose store gives no answer that verifies, read the coach first too",
          arguments: ["production", "unverified"])
    func inTheAppStore(answer: String) async throws {
        try await ShellInProcess.show([], arguments: ["-PrestoCVNextDistribution", answer]) { app in
            try await app.screen.wait(for: examples)
            expectOrder(in: app.screen)
        }
    }

    @Test("At the largest text the coach stays inside the phone's width")
    func largestText() async throws {
        try await ShellInProcess.show([], in: .phoneAtTheLargestText) { app in
            try await app.screen.wait(for: coach)
            let row = app.screen.frame(of: coach)
            #expect(row.minX >= 0 && row.maxX <= ScreenShape.phoneAtTheLargestText.width, "\(row)")
        }
    }

    /// The ways to start as VoiceOver reads them, the coach with its line, and each one under the one before.
    /// Call it once the examples show: they are the last to come, as their row waits for a read.
    private func expectOrder(in screen: ScreenInProcess, sourceLocation: SourceLocation = #_sourceLocation) {
        let ways = [coach, importing, examples, blank]
        let read = screen.names.compactMap { name in ways.first { name.hasPrefix($0) } }
        #expect(read == ways, sourceLocation: sourceLocation)
        #expect(
            screen.names.contains("\(coach), \(String(localized: "start.coach.detail"))"), "\(screen.names)",
            sourceLocation: sourceLocation)
        #expect(screen.frame(of: coach).height >= TapTarget.minimumHeight, sourceLocation: sourceLocation)
        for (above, below) in zip(ways, ways.dropFirst()) {
            #expect(
                screen.frame(of: below).minY >= screen.frame(of: above).maxY - 1, "\(below) is under \(above)",
                sourceLocation: sourceLocation)
        }
    }
}
#endif
