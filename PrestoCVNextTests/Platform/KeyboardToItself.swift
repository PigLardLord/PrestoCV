#if os(iOS)
import Testing
import UIKit

/// One test at a time holds a thing the whole process shares, whatever suite it is in. A test that needs both takes the
/// keyboard first, by its suite's trait, and then the pasteboard: two tests that each held one and waited for the
/// other's would wait for ever.
struct SharedThingToItself: SuiteTrait, TestTrait, TestScoping {
    fileprivate let thing: SharedThing
    let isRecursive = true

    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
    ) async throws {
        await Turns.take(thing)
        if thing == .keyboard { await RealKeyboard.watch() }
        let ended: Result<Void, any Error>
        do {
            ended = .success(try await SharedThing.$held.withValue(SharedThing.held.union([thing])) {
                try await function()
            })
        } catch {
            ended = .failure(error)
        }
        // The test's window has gone, and the keyboard it brought can still be on its way down
        if thing == .keyboard { await RealKeyboard.waitUntilDown() }
        await Turns.pass(thing)
        try ended.get()
    }
}

extension Trait where Self == SharedThingToItself {
    /// A field a test types in brings the keyboard's own notices to every view of the process, and a view that waits
    /// for a keyboard would take them for its own. A test that opens an alert or a sheet
    /// has the trait too, so that none opens beside a test that types.
    static var keyboardToItself: Self { SharedThingToItself(thing: .keyboard) }

    /// A test that reads what a button copied would read what another test's button copied.
    static var pasteboardToItself: Self { SharedThingToItself(thing: .pasteboard) }
}

private enum SharedThing: Sendable {
    case keyboard, pasteboard

    /// The things the running test has to itself.
    @TaskLocal static var held: Set<SharedThing> = []
}

extension UIWindow {
    /// Whether the running test has the keyboard to itself.
    static var testHasTheKeyboard: Bool { SharedThing.held.contains(.keyboard) }

    /// Shows a test's window. It becomes the key window only when the test has the keyboard to itself: the process has
    /// one key window, and a test that took it would take the cursor and the keyboard from the test that types.
    func showForTheTest() {
        if Self.testHasTheKeyboard {
            makeKeyAndVisible()
        } else {
            isHidden = false
        }
    }
}

/// Whether UIKit's own keyboard is up, as its notices tell. Those carry the screen they come from; the ones a test posts
/// (`KeyboardNotices`) carry no object, and do not count.
@MainActor
private final class RealKeyboard: NSObject {
    private static let shared = RealKeyboard()
    private var isUp = false

    /// Starts to listen, once for the process.
    static func watch() {
        _ = shared
    }

    /// Waits for the notice that the keyboard is down, five seconds at most: the next test would take it for its own.
    static func waitUntilDown() async {
        for _ in 0..<500 where shared.isUp {
            do { try await Task.sleep(for: .milliseconds(10)) } catch { return }
        }
        if shared.isUp { Issue.record("The test's keyboard is still up five seconds after the test") }
    }

    override private init() {
        super.init()
        let notices = NotificationCenter.default
        notices.addObserver(
            self, selector: #selector(comesUp), name: UIResponder.keyboardWillShowNotification, object: nil)
        notices.addObserver(
            self, selector: #selector(isDown), name: UIResponder.keyboardDidHideNotification, object: nil)
    }

    @objc private func comesUp(_ notice: Notification) {
        if notice.object != nil { isUp = true }
    }

    @objc private func isDown(_ notice: Notification) {
        if notice.object != nil { isUp = false }
    }
}

/// Whose turn it is to have each thing: the tests that wait get it in the order they asked.
@MainActor
private enum Turns {
    private static var taken: Set<SharedThing> = []
    private static var waiting: [SharedThing: [CheckedContinuation<Void, Never>]] = [:]

    static func take(_ thing: SharedThing) async {
        guard taken.contains(thing) else {
            taken.insert(thing)
            return
        }
        await withCheckedContinuation { waiting[thing, default: []].append($0) }
    }

    /// Hands the thing to the next test that waits, or puts it down when none does.
    static func pass(_ thing: SharedThing) {
        guard var line = waiting[thing], !line.isEmpty else {
            taken.remove(thing)
            return
        }
        let next = line.removeFirst()
        waiting[thing] = line
        next.resume()
    }
}
#endif
