#if os(iOS)
import Testing

/// One test at a time holds the keyboard, whatever suite it is in: a field a test types in brings the keyboard's own
/// notices to every view of the process, and a view that waits for a keyboard would take them for its own.
struct KeyboardToItself: SuiteTrait, TestTrait, TestScoping {
    let isRecursive = true

    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
    ) async throws {
        await KeyboardTurn.take()
        do {
            try await function()
        } catch {
            await KeyboardTurn.pass()
            throw error
        }
        await KeyboardTurn.pass()
    }
}

extension Trait where Self == KeyboardToItself {
    static var keyboardToItself: Self { KeyboardToItself() }
}

/// Whose turn it is to have the keyboard: the tests that wait get it in the order they asked.
@MainActor
private enum KeyboardTurn {
    private static var isTaken = false
    private static var waiting: [CheckedContinuation<Void, Never>] = []

    static func take() async {
        guard isTaken else {
            isTaken = true
            return
        }
        await withCheckedContinuation { waiting.append($0) }
    }

    /// Hands the keyboard to the next test that waits, or puts it down when none does.
    static func pass() {
        if waiting.isEmpty {
            isTaken = false
        } else {
            waiting.removeFirst().resume()
        }
    }
}
#endif
