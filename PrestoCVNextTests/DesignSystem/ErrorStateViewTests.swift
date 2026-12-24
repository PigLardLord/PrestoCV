#if os(iOS)
@testable import PrestoCV
import PrestoCVComposition
import SwiftUI
import Testing

/// The screen of an app that could not start. That a failed launch shows it, with its button in reach of a finger, is
/// in `FailedCompositionUITests`.
@MainActor
@Suite("An app that could not start says why and tries again")
struct ErrorStateViewTests {
    @Test("It names the failure for support, and Try again tries once a tap", arguments: [
        DynamicTypeSize.large, .accessibility5,
    ])
    func retry(size: DynamicTypeSize) async throws {
        var tries = 0
        let view = CompositionFailedView(failure: .storeUnavailable, retry: { tries += 1 }).dynamicTypeSize(size)
        try await ScreenInProcess.show(view) { screen in
            try await screen.wait(for: String(localized: "failed.title"))
            #expect(screen.shows(String(localized: "failed.message")))
            #expect(screen.shows(String(localized: "failed.code \("storeUnavailable")")))
            try screen.tap(String(localized: "failed.retry"))
            #expect(tries == 1)
        }
    }
}
#endif
