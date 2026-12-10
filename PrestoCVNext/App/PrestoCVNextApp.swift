import PrestoCVComposition
import SwiftUI

/// The app, which the target `PrestoCV` builds (step 5 of the plan). Everything it shows comes from
/// `PrestoCVComposition` and `PrestoCVPresentation`.
@main
struct PrestoCVNextApp: App {
    /// The only composition of the process (R4, ADR 0008), made from the launch arguments, the background time and the
    /// mail of this platform: every window shows the same one, and a retry after a failure makes a new one.
    private static let holder = CompositionHolder(
        marker: Composition.makeRunMarker(arguments: ProcessInfo.processInfo.arguments), phases: SystemApplicationPhases(),
        launch: { settlement in
            await Composition.launch(
                arguments: ProcessInfo.processInfo.arguments, settlement: settlement,
                backgroundTime: SystemBackgroundTime(), mail: SystemMailAvailability()
            )
        }
    )

    /// The run marker starts here, before any window: the holder starts once, and its observer of the app's phase lives
    /// for the process, so a Mac app with no window open still marks its quit.
    init() {
        Self.holder.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView(holder: Self.holder)
        }
    }
}
