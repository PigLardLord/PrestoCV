#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// What a row of a list reads to VoiceOver and how much room its lines take (#694): VoiceOver reads the row as one
/// element, the title first, with the note in the language the screen shows, and a detail that is empty takes no line.
/// The tree is the one SwiftUI builds for VoiceOver, read in a window of the test's own (`VoiceOverTree`); the heights
/// are measured as `TappableRowTests` measures them.
@MainActor
@Suite("ListRow")
struct ListRowTests {
    private static let title = "Site foreman"

    @Test("VoiceOver reads a row as one element, the title first")
    func voiceOverReadsOneElementTitleFirst() async throws {
        let row = ListRow(Self.title, detail: "Maasbouw", note: "list.delete.message",
                          status: StatusLine("list.row.incomplete", tone: .caution))

        let names = try await Self.voiceOverNames(of: row)

        #expect(names.count == 1, "VoiceOver stops once on the row: \(names)")
        #expect(names.first?.hasPrefix(Self.title + ", ") == true, "VoiceOver reads the title first: \(names)")
    }

    /// The screen puts words of its own in the note, formatted in the language it shows (the time since a save): the
    /// sentence around them must be in that language too, as the status line under it is.
    @Test("A row's note is in the language the screen shows")
    func noteIsInTheLanguageTheScreenShows() async throws {
        let german = Locale(identifier: "de")
        try #require(Locale.current.language.languageCode != german.language.languageCode,
                     "The row is shown in a language other than the device's")
        let note: LocalizedStringResource = "list.row.saved \("vor 2 Tagen")"
        var inGerman = note
        inGerman.locale = german
        let words = String(localized: inGerman)
        try #require(words != String(localized: note), "The note reads otherwise in the device's language: \(words)")
        let row = ListRow(Self.title, detail: "Maasbouw", note: note, status: nil)
            .environment(\.locale, german)

        let names = try await Self.voiceOverNames(of: row)

        #expect(names.joined(separator: ", ").contains(words), "The note reads \"\(words)\" in German: \(names)")
    }

    @Test("A detail that is empty takes no line: the row is shorter by the detail's line and the gap above it")
    func emptyDetailTakesNoLine() throws {
        let status = StatusLine("list.row.incomplete", tone: .caution)
        let withDetail = try laidOutSize(
            of: ListRow(Self.title, detail: "Maasbouw", note: "list.delete.message", status: status), at: .large
        )
        let withEmptyDetail = try laidOutSize(
            of: ListRow(Self.title, detail: "", note: "list.delete.message", status: status), at: .large
        )
        let detailLine = try laidOutSize(of: Text(verbatim: "Maasbouw").font(.detail), at: .large)

        #expect(
            withDetail.height - withEmptyDetail.height > detailLine.height,
            """
            A row with a detail is \(withDetail.height) points tall, with an empty one \(withEmptyDetail.height): the \
            empty detail leaves out its line of \(detailLine.height) points and the gap above it.
            """
        )
    }

    // MARK: Reading the tree

    /// The names VoiceOver reads under `view`, shown alone in a window of the test's own. SwiftUI builds the tree over
    /// the next passes of the main run loop: the walk is repeated until it reaches the row's title, for five seconds at
    /// most, and the last walk is given back.
    private static func voiceOverNames(of view: some View) async throws -> [String] {
        let restore = try await VoiceOverTree.turnOn()
        defer { restore() }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let host = UIHostingController(rootView: view)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.showForTheTest()
        defer { window.isHidden = true }
        var names = VoiceOverTree.names(under: host.view)
        for _ in 0..<200 {
            if names.contains(where: { $0.hasPrefix(Self.title) }) { break }
            try await Task.sleep(for: .milliseconds(25))
            names = VoiceOverTree.names(under: host.view)
        }
        return names
    }
}
#endif
