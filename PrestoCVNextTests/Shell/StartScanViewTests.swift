#if os(iOS)
@testable import PrestoCV
import SwiftUI
import Testing

/// "Scan a CV" among the ways to start, where the camera scans: its place, its words and its size, on the welcome and
/// in the sheet of "+". The camera it opens and the way back are in `StartScanUITests`.
@MainActor
@Suite("Scan a CV stands right under the import among the ways to start", .keyboardToItself)
struct StartScanViewTests {
    private let importing = String(localized: "start.import")
    private let scan = String(localized: "start.scan")
    private let examples = String(localized: "start.examples")
    private let blank = String(localized: "start.blank")
    private let camera = ["-PrestoCVNextScanPages", "europass"]

    @Test("The welcome reads the scan after the import and before the examples")
    func welcome() async throws {
        try await ShellInProcess.show([], arguments: camera) { app in
            try await app.screen.waitToRead(String(localized: "firstRun.message"))
            // The welcome shows before the examples are read: their row is the last to come
            try await app.screen.wait(for: examples)
            expectOrder(in: app.screen)
        }
    }

    @Test("The sheet of + holds the scan under the import, as wide and as easy to tap, with its line and its hint")
    func sheet() async throws {
        try await ShellInProcess.show([.foreman], arguments: camera) { app in
            try await openSheet(in: app)
            #expect(app.screen.names.contains("\(scan), \(String(localized: "start.scan.detail"))"))
            #expect(app.screen.element(scan)?.accessibilityHint == String(localized: "start.scan.hint"))
            expectOrder(in: app.screen)
            let row = app.screen.frame(of: scan)
            #expect(abs(row.width - app.screen.frame(of: importing).width) <= 1, "As wide as the other ways")
            #expect(row.height >= TapTarget.minimumHeight)
        }
    }

    /// The ways to start as an App Store install shows them, with no coach before them (#718).
    @Test("At the largest text the scan is on a phone's screen without scrolling, and a tap opens the camera")
    func largestText() async throws {
        let phone = ScreenShape(width: 402, height: 874, textSize: .accessibilityExtraExtraExtraLarge)
        try await ShellInProcess.show(
            [.foreman], arguments: camera + ["-PrestoCVNextDistribution", "production"], in: phone
        ) { app in
            try await openSheet(in: app)
            let row = app.screen.frame(of: scan)
            #expect(row.height >= TapTarget.minimumHeight)
            #expect(row.minX >= 0 && row.maxX <= phone.width, "\(row) is within the width")
            #expect(row.midY < phone.height, "\(row) is reached without scrolling past the import")
            try app.screen.tap(scan)
            try await app.screen.wait("The camera opens") { app.screen.names.contains("Save") }
        }
    }

    @Test("Without a camera that scans the sheet offers the other ways only")
    func noCamera() async throws {
        try await ShellInProcess.show([.foreman]) { app in
            try await openSheet(in: app)
            #expect(app.screen.shows(importing) && app.screen.shows(examples) && app.screen.shows(blank))
            #expect(!app.screen.shows(scan))
        }
    }

    private func openSheet(in app: ShellInProcess) async throws {
        try await app.screen.wait(for: "Site Foreman")
        try app.screen.tap(String(localized: "shell.add"))
        try await app.screen.wait(for: importing)
        try await app.screen.wait(for: examples)
    }

    /// The ways to start as VoiceOver reads them, and each one under the one before.
    private func expectOrder(in screen: ScreenInProcess, sourceLocation: SourceLocation = #_sourceLocation) {
        let ways = [importing, scan, examples, blank]
        let read = screen.names.compactMap { name in ways.first { name.hasPrefix($0) } }
        #expect(read == ways, sourceLocation: sourceLocation)
        for (above, below) in zip(ways, ways.dropFirst()) {
            #expect(
                screen.frame(of: below).minY >= screen.frame(of: above).maxY - 1, "\(below) is under \(above)",
                sourceLocation: sourceLocation)
        }
    }
}
#endif
