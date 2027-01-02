import PrestoCVPresentation

/// A clipboard that keeps nothing, for the tests that copy no phrase.
struct NoClipboard: TextCopying {
    func copy(_ text: String) {}
}
