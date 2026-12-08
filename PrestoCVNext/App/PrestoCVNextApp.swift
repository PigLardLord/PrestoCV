import PrestoCVComposition
import SwiftUI

/// The app, which the target `PrestoCV` builds (step 5 of the plan). Everything it shows comes from
/// `PrestoCVComposition` and `PrestoCVPresentation`.
@main
struct PrestoCVNextApp: App {
    /// The only composition of the process (R4, ADR 0008), made from the launch arguments, the background time and the
    /// mail of this platform: every window shows the same one, and a retry after a failure makes a new one.
    private static let holder = CompositionHolder(launch: { settlement in
        await Composition.launch(
            arguments: ProcessInfo.processInfo.arguments, settlement: settlement, backgroundTime: SystemBackgroundTime(),
            mail: SystemMailAvailability()
        )
    })

    /// The phase of the app as a whole, all its scenes together: active when one is, background when every one is.
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(holder: Self.holder)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // The run's mark: removed in the background so that the system ending the app there is no crash, made again
            // when the app comes back (`CompositionHolder`). The first phase counts too: a launch the system makes in the
            // background is never marked.
            switch phase {
            case .active: Self.holder.appBecameActive()
            case .background: Self.holder.appMovedToBackground()
            default: break
            }
        }
    }
}
