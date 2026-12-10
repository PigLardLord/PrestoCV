import PrestoCVPresentation
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// The phase of the app as the system tells it, for the run marker (#674): on iOS the application's active and background
/// notifications, on a Mac its active, resign and terminate notifications. It is observed once per process, by the
/// composition's holder, not by a window or a scene: a Mac app with every window closed keeps running, and its Cmd-Q
/// reaches the application and no window.
///
/// The closure runs in the notification's block on the main queue, where the system posts it, so the changes reach it in
/// the order they happened. On iOS no terminate notification is relied on: a swipe away from the app switcher happens in
/// the background.
///
/// A Mac app is never closed quietly in the background (it has no sudden termination, and every quit posts the terminate
/// notification), so on a Mac an app that is not frontmost is `inactive`, a phase that changes nothing: a crash while another
/// app is in front is told, and a launch that settles before its first activation keeps `launching`.
struct SystemApplicationPhases: ApplicationPhases {
    @MainActor
    var launchesInBackground: Bool {
        #if os(iOS)
        // The system's prewarm signal (Apple, "Reducing your app's launch time"): the only sign of a launch in the background
        PrewarmSignal.isSet(in: ProcessInfo.processInfo.environment)
        #else
        false
        #endif
    }

    @MainActor
    func current() -> ApplicationPhase {
        #if os(iOS)
        switch UIApplication.shared.applicationState {
        case .active: .active
        case .inactive: .inactive
        case .background: .background
        @unknown default: .inactive
        }
        #else
        NSApplication.shared.isActive ? .active : .inactive
        #endif
    }

    @MainActor
    func observe(_ change: @escaping @Sendable (ApplicationPhase) -> Void) {
        let center = NotificationCenter.default
        for (name, phase) in Self.changes {
            // The observer lives as long as the process: there is no window or scene whose end would remove it
            _ = center.addObserver(forName: name, object: nil, queue: .main) { _ in change(phase) }
        }
    }

    private static var changes: [(Notification.Name, ApplicationPhase)] {
        #if os(iOS)
        [(UIApplication.didBecomeActiveNotification, .active), (UIApplication.didEnterBackgroundNotification, .background)]
        #else
        [
            (NSApplication.didBecomeActiveNotification, .active), (NSApplication.didResignActiveNotification, .inactive),
            (NSApplication.willTerminateNotification, .terminating),
        ]
        #endif
    }
}
