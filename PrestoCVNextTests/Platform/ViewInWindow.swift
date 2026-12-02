#if os(iOS)
import SwiftUI
import Testing
import UIKit

/// Whether a view has heard the test's own notice: from then on, it hears the keyboard's notices too.
@MainActor
final class Heard {
    var value = false
}

/// A view shown in a window of the app, as the keyboard tests need it.
@MainActor
enum ViewInWindow {
    /// Shows `view` in a window of its own, and waits until it hears notices; the caller hides the window when done.
    /// SwiftUI starts a view's `onReceive` listeners and runs its `onChange(initial:)` in an update after the one that
    /// first draws it: a keyboard notice posted before then reaches no one, and the tests then read a view that missed
    /// it. The view listens to `ping`, a notice of the tests only, and sets `heard` when it arrives; the test's notice
    /// is heard from the same update as the keyboard's.
    static func present<Content: View>(
        _ view: Content, heard: Heard, ping: Notification.Name
    ) async throws -> (UIHostingController<Content>, UIWindow) {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let host = UIHostingController(rootView: view)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        for _ in 0..<200 {
            NotificationCenter.default.post(name: ping, object: nil)
            if heard.value { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        if !heard.value { window.isHidden = true }
        try #require(heard.value, "Within five seconds, the view hears notices")
        return (host, window)
    }
}
#endif
