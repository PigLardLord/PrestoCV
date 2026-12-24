/// How much room the editor's notice may take (#402, decision 9). Where the form is short of room, the notice above
/// the form takes at most a share of the editor's height and scrolls inside, so the form stays in reach: a quarter
/// where the height is compact, as in landscape on an iPhone, and half at an accessibility text size, where a quarter
/// showed a few words of a notice and none of its buttons (#682). Elsewhere it takes what it needs. Also when the room
/// the form shows its rows in has shrunk, so that a row just added is brought back into view (#641). The view reads the
/// size class, the text size and the heights; the rules are here, where a test reaches them without a screen.
public struct EditorChrome: Hashable, Sendable {
    /// The share of the editor's height the notice takes at most where the height is compact, at a regular text size.
    public static let noticeShareOfHeight = 0.25
    /// The share of the editor's height the notice takes at most at an accessibility text size, whatever the height:
    /// room for a notice's first sentence, which says what to do, with the form still in reach (#682).
    public static let noticeShareAtAccessibilitySizes = 0.5

    /// The least change of the room the form shows its rows in that counts, in points. The form's insets may wobble by
    /// a fraction of a point in rounding (372.00000000000006 for 372, as once while the bar's large title grew), which
    /// is no change of room; the keyboard and the Done bar take tens of points.
    public static let leastChangeOfRoom = 1.0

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

    /// Whether the room the form shows its rows in has shrunk from `old` to `new` points, by `leastChangeOfRoom` or
    /// more.
    public static func roomShrank(from old: Double, to new: Double) -> Bool {
        old - new >= leastChangeOfRoom
    }
}
