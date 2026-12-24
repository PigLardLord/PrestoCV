#if os(iOS)
import PrestoCVComposition
import PrestoCVPresentation
import SwiftUI
import Testing
@testable import PrestoCV

/// The first screen in process, over a holder whose first launch fails and whose second opens a real store.
@MainActor
@Suite("Root: a launch that fails offers another, and the one that works shows the CVs")
struct RootViewTests {

    @Test("Try Again after a failed launch launches again and shows the CVs, the second of a title numbered")
    func secondLaunchShowsTheCVs() async throws {
        let store = ["PrestoCV", "-PrestoCVNextStorage", "root-\(UUID().uuidString)"]
        var twin = SeededCV.surveyor
        twin.title = "Site Foreman"
        let arguments = try store + ["-PrestoCVNextReadyDesigns"] + SeededCV.arguments([.foreman, twin])
        let launches = Launches()
        let holder = CompositionHolder(
            marker: Composition.makeRunMarker(arguments: store), phases: SystemApplicationPhases(),
            launch: { settlement in
                guard await launches.next() > 1 else { return .failed(.storeUnavailable) }
                return await Composition.launch(
                    arguments: arguments, settlement: settlement, backgroundTime: SystemBackgroundTime(),
                    mail: SystemMailAvailability(), scanning: SystemDocumentScanning())
            })
        // The list reads the store only while the app is active, and a hosted view has no scene to say so
        let root = RootView(holder: holder).environment(\.scenePhase, .active)
        try await ScreenInProcess.show(root) { screen in
            try await screen.wait(for: String(localized: "failed.title"))
            #expect(await launches.count == 1)
            try screen.tap(String(localized: "failed.retry"))
            try await screen.wait(for: "Site Foreman, Dario Venn")
            try await screen.wait(
                for: String(localized: "shell.numbered \("Site Foreman") \(2)") + ", Orla Penhaligon")
            #expect(!screen.shows(String(localized: "failed.title")))
            #expect(await launches.count == 2)
        }
    }
}

/// The launches asked for so far.
private actor Launches {
    private(set) var count = 0

    func next() -> Int {
        count += 1
        return count
    }
}
#endif
