#if os(iOS)
@testable import PrestoCV
import PrestoCVComposition
import SwiftUI
import Testing
import UIKit

/// A screen of the app, made by the app's own composition and shown in a window of the process the tests run in: read
/// by the names VoiceOver reaches, and tapped by them, with no second process to launch and to ask. It shows neither
/// gestures, nor the keyboard, nor a system sheet: those stay with the UI tests.
@MainActor
final class ScreenInProcess {
    private let window: UIWindow
    private let letTheTreeGo: () -> Void

    /// Shows `screen` in a window taller than a device, so that a form lays out all its rows with no scrolling.
    private init<Screen: View>(_ screen: Screen) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        letTheTreeGo = try VoiceOverTree.turnOn()
        window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 2400)
        window.rootViewController = UIHostingController(rootView: screen)
        window.makeKeyAndVisible()
    }

    /// Shows `screen` while `body` runs, and closes its window when it ends, also by an error.
    static func show<Screen: View>(_ screen: Screen, _ body: (ScreenInProcess) async throws -> Void) async throws {
        let shown = try ScreenInProcess(screen)
        defer { shown.close() }
        try await body(shown)
    }

    /// The composition the app launches with on an empty store of its own, the store's tips answering as `tips` says.
    static func composition(tips: String) async throws -> Composition {
        let arguments = [
            "PrestoCV", "-PrestoCVNextEmptyStorage", "-PrestoCVNextReadyDesigns", "-PrestoCVNextTips", tips,
        ]
        let state = await Composition.launch(
            arguments: arguments, settlement: TraceSettlement(), backgroundTime: SystemBackgroundTime(),
            mail: SystemMailAvailability(), scanning: SystemDocumentScanning())
        guard case .ready(let composition) = state else {
            throw LaunchFailed(state: "\(state)")
        }
        return composition
    }

    struct LaunchFailed: Error {
        let state: String
    }

    /// The names VoiceOver reaches now, from the top of the screen.
    var names: [String] {
        VoiceOverTree.names(under: window)
    }

    /// Waits until VoiceOver reaches a name that starts with `start`: a row reads its name first, then its value.
    func wait(for start: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await wait("\(start) shows", sourceLocation: sourceLocation) { self.shows(start) }
    }

    /// Waits until `condition` holds, five seconds at most; a wait that ends without it tells what the screen reads.
    func wait(
        _ what: String, sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool
    ) async throws {
        for _ in 0..<200 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        try #require(condition(), "\(what); the screen reads \(names)", sourceLocation: sourceLocation)
    }

    func shows(_ start: String) -> Bool {
        element(start) != nil
    }

    /// Whether the row whose name starts with `start` can be chosen; false when there is none.
    func isEnabled(_ start: String) -> Bool {
        guard let element = element(start) else { return false }
        return !element.accessibilityTraits.contains(.notEnabled)
    }

    /// Chooses the row whose name starts with `start`, as VoiceOver's double tap does.
    func tap(_ start: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let element = try #require(
            element(start), "\(start) is there to tap; the screen reads \(names)", sourceLocation: sourceLocation)
        #expect(element.accessibilityActivate(), "\(start) takes the tap", sourceLocation: sourceLocation)
    }

    private func element(_ start: String) -> NSObject? {
        VoiceOverTree.element(startingWith: start, under: window)
    }

    private func close() {
        window.isHidden = true
        window.rootViewController = nil
        letTheTreeGo()
    }
}
#endif
