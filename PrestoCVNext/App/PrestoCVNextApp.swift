import PrestoCVComposition
import SwiftUI

/// The app, which the target `PrestoCV` builds (step 5 of the plan). Everything it shows comes from
/// `PrestoCVComposition` and `PrestoCVPresentation`.
@main
struct PrestoCVNextApp: App {
    /// The only composition of the process (R4, ADR 0008), made from the launch arguments, the background time and the
    /// mail and document camera of this platform: every window shows the same ones, and a retry after a failure makes new ones.
    private static let holder = CompositionHolder(launch: { settlement in
        await Composition.launch(
            arguments: ProcessInfo.processInfo.arguments, settlement: settlement, backgroundTime: SystemBackgroundTime(),
            mail: SystemMailAvailability(), scanning: SystemDocumentScanning()
        )
    })

    var body: some Scene {
        WindowGroup {
            RootView(holder: Self.holder)
        }
    }
}
