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

    @Test("At the largest text the scan is right under the import, inside a phone's width, and a tap opens the camera")
    func largestText() async throws {
        let phone = ScreenShape(width: 402, height: 874, textSize: .accessibilityExtraExtraExtraLarge)
        try await ShellInProcess.show([.foreman], arguments: camera, in: phone) { app in
            try await openSheet(in: app)
            let row = app.screen.frame(of: scan)
            #expect(row.height >= TapTarget.minimumHeight)
            #expect(row.minX >= 0 && row.maxX <= phone.width, "\(row) is within the width")
            #expect(row.minY >= app.screen.frame(of: importing).maxY - 1, "\(row) is under the import")
            try app.screen.tap(scan)
            try await app.screen.wait("The camera opens") { app.screen.names.contains("Save") }
        }
    }

    @Test("At the largest text the sheet goes on under its first screen, and scrolling brings the scan whole on it")
    func reachedByScrolling() async throws {
        let phone = ScreenShape(width: 402, height: 874, textSize: .accessibilityExtraExtraExtraLarge)
        try await ShellInProcess.show([.foreman], arguments: camera, in: phone) { app in
            try await openSheet(in: app)
            let first = app.screen.frame(of: scan)
            #expect(first.maxY > phone.height, "\(first) is not whole on the first screen")
            let sheet = try #require(app.screen.scroller, "The sheet scrolls")
            #expect(sheet.isScrollEnabled && sheet.panGestureRecognizer.isEnabled, "A finger scrolls the sheet")
            let bar = app.screen.frame(of: String(localized: "export.close")).maxY
            try await app.screen.wait("The scan is whole under the bar") {
                app.screen.scroll(sheet, to: scan, below: bar)
                let row = app.screen.frame(of: scan)
                return !row.isEmpty && row.minY >= bar - 1 && row.maxY <= phone.height
            }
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
