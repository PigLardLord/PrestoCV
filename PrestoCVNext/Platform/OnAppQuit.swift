import SwiftUI
#if os(macOS)
import AppKit
#endif

extension View {
    /// Calls `quit` when the app quits, which only a Mac app does while it runs: an iPhone or iPad app is moved to the
    /// background first and ended by the system, with no word to the app.
    func onAppQuit(_ quit: @escaping @MainActor () -> Void) -> some View {
        #if os(macOS)
        onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in quit() }
        #else
        self
        #endif
    }
}
