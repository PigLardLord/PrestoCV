#if canImport(StoreKit)
import PrestoCVWorkflowPorts
#if os(macOS)
import AppKit
#endif

/// The watch of a tap's window, started at the tap for the purchase it starts (`TipSelling.watched(_:)`). A Mac's window
/// does not say that it closed, and a closed window that is not released may stay among the app's windows, so its closing
/// is recorded from the tap (`TipWindowClosure`). The record keeps the watch: it lasts as long as the purchase holding the
/// window, and ends with it, whatever becomes of the view where the person tapped. A scene tells its own state, so
/// elsewhere nothing is watched.
enum TipWindowWatch {
    /// `window` with the record of its closing, on a Mac; `window` as it is elsewhere, and for a window not known or gone.
    @MainActor
    static func started(on window: TipWindow) -> TipWindow {
        #if os(macOS)
        guard let shown = window.current() as? NSWindow else { return window }
        let watch = ClosingWatch()
        let closure = TipWindowClosure(keeping: watch)
        watch.closure = closure
        NotificationCenter.default.addObserver(
            watch, selector: #selector(ClosingWatch.windowWillClose(_:)), name: NSWindow.willCloseNotification,
            object: shown)
        return TipWindow(weak: shown, closure: closure)
        #else
        return window
        #endif
    }
}

#if os(macOS)
/// Marks the record closed when its window closes. The record keeps this observer and the observer only points back at
/// it, so the two go together; the notification center does not keep an observer added with a selector, and stops sending
/// to it once it is gone.
@MainActor
private final class ClosingWatch: NSObject {
    weak var closure: TipWindowClosure?

    @objc func windowWillClose(_ notification: Notification) {
        closure?.markClosed()
    }
}
#endif
#endif
