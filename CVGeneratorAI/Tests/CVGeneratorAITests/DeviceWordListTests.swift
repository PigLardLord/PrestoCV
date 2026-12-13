import Foundation
import Synchronization
import Testing
@testable import CVGeneratorAI

/// The device's spelling dictionary is a main-actor class, so only a lookup on the main thread reads it. Anywhere else
/// the lookup answers at once that there is no dictionary: a thread of the shared pool that waited for the main thread
/// stopped the package's other tests whenever one test kept the main thread busy (#723). The app checks its drafts on
/// the main actor.
@MainActor
@Suite("The device's dictionary: read on the main thread only")
struct DeviceWordListTests {
    @Test("On the main thread the device's dictionary knows a word and no invented one; it has no unknown language")
    func onTheMainThread() {
        let dictionary = DeviceWordList()

        #expect(dictionary.knows("teacher", inLanguage: "en") == true)
        #expect(dictionary.knows("glorbexquint", inLanguage: "en") == false)
        #expect(dictionary.knows("teacher", inLanguage: "xx") == nil)
    }

    @Test("Off the main thread the device's dictionary has none, and does not wait for the busy main thread (#723)")
    func offTheMainThread() {
        let lookup = Lookup()
        Thread { lookup.give(DeviceWordList().knows("teacher", inLanguage: "en")) }.start()

        // Keeps the main thread busy, as a test that holds it does, until the lookup answers. The lookup runs on a
        // thread of its own, not on the pool the other tests share, so only a wait for the main thread can keep it
        // from answering; the bound, about ten seconds, only ends the wait of such a lookup.
        var waited = 0
        while lookup.answer == nil && waited < 10_000 {
            usleep(1_000)
            waited += 1
        }

        #expect(
            lookup.answer == Lookup.Answer(knows: nil),
            "the lookup waited for the main thread, which this test keeps busy"
        )
    }
}

/// What a lookup on another thread answered: nil until it answers.
private final class Lookup: Sendable {
    struct Answer: Equatable {
        let knows: Bool?
    }

    private let given = Mutex<Answer?>(nil)

    var answer: Answer? { given.withLock { $0 } }

    func give(_ knows: Bool?) {
        given.withLock { $0 = Answer(knows: knows) }
    }
}
