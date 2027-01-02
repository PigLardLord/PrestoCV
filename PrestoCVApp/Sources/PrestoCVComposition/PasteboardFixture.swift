#if DEBUG
/// A text the app puts on the system's clipboard once its shell shows (`-PrestoCVNextPasteboard`), for the import to
/// paste: the system takes the paste as the app's own and shows no notice of a paste from another app over a store
/// screenshot (#408), and the import takes the text as another app's, as it offers none of this app's copies (#1070).
/// Only a Debug build has the type (`ReleaseHygieneTests`).
public struct PasteboardFixture: Sendable {
    let text: String

    /// Puts the text on the clipboard through `copy`, which leaves out the mark of the app's own copies.
    @MainActor
    public func fill(through copy: @MainActor (String) -> Void) {
        copy(text)
    }
}
#endif
