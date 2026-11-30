#if DEBUG
/// A text the app puts on the system's clipboard once its shell shows, as if the person had copied it in the app
/// (`-PrestoCVNextPasteboard`), so that a paste of it is the app's own and the system shows no notice of a paste from
/// another app over a store screenshot (#408). Only a Debug build has the type (`ReleaseHygieneTests`).
public struct PasteboardFixture: Sendable {
    let text: String

    /// Puts the text on the clipboard through `copy`, the app's own copy to the clipboard.
    @MainActor
    public func fill(through copy: @MainActor (String) -> Void) {
        copy(text)
    }
}
#endif
