import SwiftUI

/// How a button stands among the others of its notice or screen (HIG: Buttons): the way to take is filled, another way is
/// bordered, and a way that drops what the person made is red and never filled.
enum ButtonEmphasis: Hashable, Sendable {
    /// The way to take, the one that keeps the person's work: filled. One per notice or screen at most.
    case preferred
    /// Another way, which drops nothing: bordered.
    case standard
    /// A way that drops what the person made: bordered, in red.
    case destructive

    /// The role the system gives the button. The destructive role draws the button in red.
    var role: ButtonRole? {
        switch self {
        case .destructive: .destructive
        case .preferred, .standard: nil
        }
    }
}

/// A button with a bezel in the content of a screen or a notice (bar buttons keep the system's look). It is Apple's
/// large rounded button: about 50 points tall at the default text size, never under the smallest tap target, and it
/// grows with the text, so no minimum height goes inside it. A preferred button is filled with the fill of the filled
/// controls, on which white reads in both modes (`Color.filledControl`). A bordered button keeps the system's grey fill
/// and takes a label colour that reads on it (`borderedLabel`, `borderedRemovalLabel`).
///
/// It is the one button with a bezel: a screen that needs another one adds an emphasis or a form here.
struct ActionButton<Label: View>: View {
    private let emphasis: ButtonEmphasis
    private let action: () -> Void
    private let label: Label
    @Environment(\.isEnabled) private var isEnabled

    init(emphasis: ButtonEmphasis, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.emphasis = emphasis
        self.action = action
        self.label = label()
    }

    var body: some View {
        styled(Button(role: emphasis.role, action: action) { words })
            .buttonBorderShape(.action)
            .controlSize(.large)
    }

    @ViewBuilder
    private func styled(_ button: some View) -> some View {
        switch emphasis {
        case .preferred:
            button
                .buttonStyle(.borderedProminent)
                .tint(.filledControl)
        case .standard, .destructive:
            button
                .buttonStyle(.bordered)
        }
    }

    /// The label. A bordered button that is on takes a colour that reads on its grey fill, on the label itself: a tint
    /// on the button would colour the fill too (#730). A button that is off keeps the system's grey.
    @ViewBuilder
    private var words: some View {
        if emphasis == .standard && isEnabled {
            label.foregroundStyle(Color.borderedLabel)
        } else if emphasis == .destructive && isEnabled {
            label.foregroundStyle(Color.borderedRemovalLabel)
        } else {
            label
        }
    }
}

extension ActionButton where Label == WholeWordsText {
    /// A button whose label is its title alone.
    init(_ title: LocalizedStringResource, emphasis: ButtonEmphasis, action: @escaping () -> Void) {
        self.init(emphasis: emphasis, action: action) { WholeWordsText(title) }
    }
}

extension ActionButton where Label == WideButtonWords {
    /// A button as wide as its column, such as the one action under the text of a screen.
    init(wide title: LocalizedStringResource, emphasis: ButtonEmphasis, action: @escaping () -> Void) {
        self.init(emphasis: emphasis, action: action) { WideButtonWords(title) }
    }
}

/// The title of a button that takes the width it is given.
struct WideButtonWords: View {
    private let title: LocalizedStringResource

    fileprivate init(_ title: LocalizedStringResource) {
        self.title = title
    }

    var body: some View {
        WholeWordsText(title)
            .frame(maxWidth: .infinity)
    }
}
