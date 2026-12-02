#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// The fields of a view as the test sees them: the one with the keyboard, and where VoiceOver's focus was sent.
@MainActor
@Observable
private final class FieldsOnScreen {
    var typing: String?
    var spoken: [String] = []
    /// How many times Done took the keyboard away.
    var keyboardPutAway = 0

    init(typing: String?) {
        self.typing = typing
    }
}

/// The focus a view gives Done, read from and written to `FieldsOnScreen`: XCUITest cannot read VoiceOver's focus.
@MainActor
private struct FocusOnScreen: DoneFocus {
    let fields: FieldsOnScreen

    var typing: String? { fields.typing }

    func putKeyboardAway() {
        fields.typing = nil
        fields.keyboardPutAway += 1
    }

    func speak(_ field: String) {
        fields.spoken.append(field)
    }
}

/// Whether the view has heard the test's own notice: from then on, it hears the keyboard's notices too.
@MainActor
private final class HeardPing {
    var value = false
}

/// A view with the Done bar for fields of one kind, or of two kinds as in the editor, and a text beside it.
private struct ViewWithDone: View {
    /// A notice of the tests only, which the view listens to beside the keyboard's.
    static let ping = Notification.Name("DoneAboveTheKeyboardTests.ping")
    let details: FieldsOnScreen
    let rows: FieldsOnScreen?
    let heard: HeardPing
    @State private var afterDone = AfterDone<String>()
    @State private var afterDoneOfTwo = AfterDone<FieldOfTwoKinds<String, String>>()

    var body: some View {
        Group {
            if let rows {
                under.doneAboveTheKeyboard(
                    "import.done", focus: FocusOnScreen(fields: details), FocusOnScreen(fields: rows),
                    afterDone: $afterDoneOfTwo
                )
            } else {
                under.doneAboveTheKeyboard("import.done", focus: FocusOnScreen(fields: details), afterDone: $afterDone)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Self.ping)) { _ in heard.value = true }
    }

    private var under: some View {
        Text(verbatim: "The view under the bar")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension AboveTheKeyboardTests {
    /// Done as VoiceOver activates it, with a double tap: the modifier gives VoiceOver's focus back to the field Done
    /// closed, once the bar has folded (#479), also when Done is activated again while the bar rides down (#608).
    /// Nested in the bar's suite, which runs one test at a time: these tests post the keyboard's notices as well.
    @Suite("doneAboveTheKeyboard: VoiceOver goes back to the field Done closed")
    @MainActor
    struct DoneAboveTheKeyboardTests {
        private let title: LocalizedStringResource = "import.done"

        /// Done reads the field before it takes the keyboard away: had it read the field after, or not at all, VoiceOver
        /// would have no field to go back to.
        @Test("Once the keyboard is down, not while it goes down, VoiceOver goes back to the field Done closed")
        func voiceOverGoesBackOnceTheKeyboardIsDown() async throws {
            let restore = try VoiceOverTree.turnOn()
            defer { restore() }
            let details = FieldsOnScreen(typing: "email")
            let (host, window) = try await present(details: details, rows: nil)
            defer { window.isHidden = true }
            KeyboardNotices.post(UIResponder.keyboardWillShowNotification, in: window)

            let activated = try await done(under: host.view).accessibilityActivate()
            KeyboardNotices.post(UIResponder.keyboardWillHideNotification, in: window)
            await settle(host)
            #expect(activated && details.keyboardPutAway == 1, "VoiceOver's double tap on Done takes the keyboard away")
            #expect(details.spoken.isEmpty, "While the keyboard goes down, VoiceOver stays: \(details.spoken)")

            KeyboardNotices.post(UIResponder.keyboardDidHideNotification, in: window)
            try await waitUntil { !details.spoken.isEmpty }
            #expect(details.spoken == ["email"], "Once the keyboard is down, VoiceOver goes back to the field, once")
        }

        /// The editor has two kinds of fields, its details and its rows', each with its own focus: VoiceOver goes back
        /// to the field of the kind that had the keyboard. With no on-screen keyboard, the bar folds at once.
        @Test("With fields of two kinds, VoiceOver goes back to the field of the kind Done closed")
        func voiceOverGoesBackToTheKindDoneClosed() async throws {
            let restore = try VoiceOverTree.turnOn()
            defer { restore() }
            let details = FieldsOnScreen(typing: nil)
            let rows = FieldsOnScreen(typing: "title of row 2")
            let (host, window) = try await present(details: details, rows: rows)
            defer { window.isHidden = true }

            let activated = try await done(under: host.view).accessibilityActivate()
            try await waitUntil { !rows.spoken.isEmpty }

            #expect(activated && rows.keyboardPutAway == 1, "VoiceOver's double tap on Done takes the keyboard away")
            #expect(rows.spoken == ["title of row 2"], "VoiceOver goes back to the row's field Done closed")
            #expect(details.spoken.isEmpty, "No detail had the keyboard: \(details.spoken)")
        }

        /// The bar rides down with the keyboard and VoiceOver still reads Done there, so a quick second double tap
        /// reaches it (#608): it finds no field with the keyboard, and must not undo what the first one closed.
        @Test("Done activated again while the bar rides down still leaves VoiceOver on the field the first Done closed")
        func doneTwiceWhileTheBarRidesDown() async throws {
            let restore = try VoiceOverTree.turnOn()
            defer { restore() }
            let details = FieldsOnScreen(typing: "email")
            let (host, window) = try await present(details: details, rows: nil)
            defer { window.isHidden = true }
            KeyboardNotices.post(UIResponder.keyboardWillShowNotification, in: window)
            _ = try await done(under: host.view).accessibilityActivate()
            KeyboardNotices.post(UIResponder.keyboardWillHideNotification, in: window)
            await settle(host)
            #expect(details.spoken.isEmpty, "While the bar rides down, VoiceOver stays: \(details.spoken)")

            let again = try await done(under: host.view).accessibilityActivate()
            KeyboardNotices.post(UIResponder.keyboardDidHideNotification, in: window)
            try await waitUntil { !details.spoken.isEmpty }

            #expect(again && details.keyboardPutAway == 2, "The second double tap reaches Done while the bar rides down")
            #expect(details.spoken == ["email"], "VoiceOver goes back to the field the first Done closed, once")
        }

        // MARK: Showing the view

        /// Shows the view in a window of its own, and waits until it hears notices, as the bar's tests do; the caller
        /// hides the window when done.
        private func present(
            details: FieldsOnScreen, rows: FieldsOnScreen?
        ) async throws -> (UIHostingController<ViewWithDone>, UIWindow) {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let heard = HeardPing()
            let host = UIHostingController(rootView: ViewWithDone(details: details, rows: rows, heard: heard))
            let window = UIWindow(windowScene: scene)
            window.rootViewController = host
            window.makeKeyAndVisible()
            for _ in 0..<200 {
                NotificationCenter.default.post(name: ViewWithDone.ping, object: nil)
                if heard.value { break }
                try await Task.sleep(for: .milliseconds(25))
            }
            if !heard.value { window.isHidden = true }
            try #require(heard.value, "Within five seconds, the view hears notices")
            return (host, window)
        }

        /// The Done button VoiceOver reaches under `view`, waited for five seconds at most: SwiftUI builds the tree
        /// over the next passes of the main run loop.
        private func done(under view: UIView) async throws -> NSObject {
            let words = String(localized: title)
            var button = VoiceOverTree.element(named: words, under: view)
            for _ in 0..<200 {
                if button != nil { break }
                try await Task.sleep(for: .milliseconds(25))
                button = VoiceOverTree.element(named: words, under: view)
            }
            return try #require(button, "VoiceOver reaches the Done button: \(VoiceOverTree.names(under: view))")
        }

        /// Waits until `holds` is true, for five seconds at most: SwiftUI runs the view's updates in later passes of
        /// the main run loop.
        private func waitUntil(_ holds: () -> Bool) async throws {
            for _ in 0..<200 {
                if holds() { return }
                try await Task.sleep(for: .milliseconds(25))
            }
        }

        /// Lets SwiftUI run the updates the notice just posted asks for, and the work it queued: the view lays out, so
        /// its changes reach the modifiers' `onChange`, then the main queue runs once. No time is waited.
        private func settle(_ host: UIHostingController<ViewWithDone>) async {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            await withCheckedContinuation { done in
                DispatchQueue.main.async { done.resume() }
            }
        }
    }
}
#endif
