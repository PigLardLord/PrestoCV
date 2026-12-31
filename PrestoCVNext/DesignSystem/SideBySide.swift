import SwiftUI

/// What stands side by side. It decides how the pieces line up and how far apart they are, so that a screen never
/// writes an alignment or a gap of its own.
enum SideBySidePieces: CaseIterable {
    /// The parts of one row, such as its texts and its level: centred on each other
    case rowParts
    /// A text of several lines and the button that acts on it: level at the top
    case textAndButton
    /// A tile, or the app's icon, and the words beside it
    case tileAndWords
    /// The number of a step and the words of the step: level at the first line, so that the lines of the words stand
    /// under each other
    case numberAndWords
    /// The mark in front of something the person can take, and its words: level at the first line
    case markAndWords
    /// The box of a field, whose label stands over both, and the button that takes what it holds: level at the bottom
    case fieldAndButton

    fileprivate var alignment: VerticalAlignment {
        switch self {
        case .rowParts, .tileAndWords: .center
        case .textAndButton: .top
        case .numberAndWords, .markAndWords: .firstTextBaseline
        case .fieldAndButton: .bottom
        }
    }

    fileprivate var gap: CGFloat {
        switch self {
        case .rowParts, .textAndButton, .fieldAndButton: Spacing.small
        case .tileAndWords, .numberAndWords, .markAndWords: Spacing.medium
        }
    }
}

/// Pieces side by side; one under the other, at the leading edge, at the accessibility text sizes, where a line has
/// no room for two. The two buttons of a card stand in a `QuietCapsulePair`, which looks at the room they need.
struct SideBySide<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    private let pieces: SideBySidePieces
    private let content: Content

    init(_ pieces: SideBySidePieces, @ViewBuilder content: () -> Content) {
        self.pieces = pieces
        self.content = content()
    }

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: pieces.gap))
            : AnyLayout(HStackLayout(alignment: pieces.alignment, spacing: pieces.gap))
        layout {
            content
        }
    }
}

/// A name and, at the far side of the line, its value. At the accessibility text sizes the value goes under the name,
/// so a long one is never cut.
struct NameAndValue<Name: View, Value: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    private let name: Name
    private let value: Value

    init(@ViewBuilder name: () -> Name, @ViewBuilder value: () -> Value) {
        self.name = name()
        self.value = value()
    }

    var body: some View {
        SideBySide(.rowParts) {
            name
            if !textSize.isAccessibilitySize {
                Spacer(minLength: Spacing.small)
            }
            value
        }
    }
}
