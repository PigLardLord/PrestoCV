import SwiftUI

/// What stands side by side. It decides how the pieces line up and how far apart they are, so that a screen never
/// writes an alignment or a gap of its own.
enum SideBySidePieces: CaseIterable {
    /// The parts of one row, such as its texts and its level: centred on each other
    case rowParts
    /// Texts that read as one line: on the baseline of their first line
    case textRun
    /// Fields, each with its label above it: level at the top, and further apart
    case fieldsInARow

    fileprivate var alignment: VerticalAlignment {
        switch self {
        case .rowParts: .center
        case .textRun: .firstTextBaseline
        case .fieldsInARow: .top
        }
    }

    fileprivate var gap: CGFloat {
        switch self {
        case .rowParts, .textRun: Spacing.small
        case .fieldsInARow: Spacing.medium
        }
    }
}

/// Pieces side by side; one under the other, at the leading edge, at the accessibility text sizes, where a line has
/// no room for two. With `sheetDetents()`, this is where the folder reads the text size to switch a layout.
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
