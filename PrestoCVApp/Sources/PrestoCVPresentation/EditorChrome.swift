/// How much room the editor's notice may take (#402, decision 9). Where the form is short of room, the notice above
/// the form takes at most a share of the editor's height and scrolls inside, so the form stays in reach: a quarter
/// where the height is compact, as in landscape on an iPhone, and half at an accessibility text size, where a quarter
/// showed a few words of a notice and none of its buttons (#682). Elsewhere it takes what it needs. The view reads the
/// size class, the text size and the heights; the rule is here, where a test reaches it without a screen.
public struct EditorChrome: Hashable, Sendable {
    /// The share of the editor's height the notice takes at most where the height is compact, at a regular text size.
    public static let noticeShareOfHeight = 0.25
    /// The share of the editor's height the notice takes at most at an accessibility text size, whatever the height:
    /// room for a notice's first sentence, which says what to do, with the form still in reach (#682).
    public static let noticeShareAtAccessibilitySizes = 0.5

    /// Whether the editor's height is compact (an unknown size class is not).
    public let isCompactHeight: Bool
    /// Whether the person reads at an accessibility text size.
    public let isAccessibilitySize: Bool

    public init(isCompactHeight: Bool, isAccessibilitySize: Bool) {
        self.isCompactHeight = isCompactHeight
        self.isAccessibilitySize = isAccessibilitySize
    }

    /// Whether the form is short of room, so that the notice above it is capped.
    public var isShortOfRoom: Bool { isCompactHeight || isAccessibilitySize }

    /// The height the notice is given, or nil when it takes its own: `fullHeight` is the notice's own height, and
    /// `editorHeight` the editor's (0 while it is not known yet).
    public func noticeHeight(fullHeight: Double, editorHeight: Double) -> Double? {
        guard isShortOfRoom, editorHeight > 0 else { return nil }
        let share = isAccessibilitySize ? Self.noticeShareAtAccessibilitySizes : Self.noticeShareOfHeight
        return min(fullHeight, editorHeight * share)
    }
}
