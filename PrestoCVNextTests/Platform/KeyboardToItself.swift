#if os(iOS)
import Testing

/// One test at a time holds a thing the whole process shares, whatever suite it is in. A test takes one such thing at
/// most: two tests that each held one and waited for the other's would wait for ever.
struct SharedThingToItself: SuiteTrait, TestTrait, TestScoping {
    fileprivate let thing: SharedThing
    let isRecursive = true

    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void
    ) async throws {
        await Turns.take(thing)
        do {
            try await function()
        } catch {
            await Turns.pass(thing)
            throw error
        }
        await Turns.pass(thing)
    }
}

extension Trait where Self == SharedThingToItself {
    /// A field a test types in brings the keyboard's own notices to every view of the process, and a view that waits
    /// for a keyboard would take them for its own.
    static var keyboardToItself: Self { SharedThingToItself(thing: .keyboard) }

    /// A test that reads what a button copied would read what another test's button copied.
    static var pasteboardToItself: Self { SharedThingToItself(thing: .pasteboard) }
}

private enum SharedThing: Sendable {
    case keyboard, pasteboard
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
