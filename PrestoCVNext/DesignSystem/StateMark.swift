import SwiftUI

/// Where a thing the person can take stands, as the mark in front of it: an empty grey circle while it is only offered,
/// a green tick once it is taken, a dashed amber circle while it is chosen and lacks something of the person's (#720).
/// The shape says it as the colour does. VoiceOver skips the mark: the piece around it says the same in words.
enum StateMark: CaseIterable {
    /// It is offered, and not taken
    case open
    /// It is taken: a phrase that is in the CV
    case taken
    /// It is chosen, and waits for something of the person's
    case waiting

    fileprivate var symbol: Symbol {
        switch self {
        case .open: Symbol.notTaken
        case .taken: Symbol.done
        case .waiting: Symbol.waits
        }
    }

    fileprivate var colour: Color {
        switch self {
        case .open: Color.secondary
        case .taken: Color.savedMark
        case .waiting: Color.statusCaution
        }
    }
}

/// The mark itself, in a column of its own, so that the words after it stand under each other whatever it is.
struct StateMarkImage: View {
    private let mark: StateMark
    @ScaledMetric(relativeTo: .title3) private var width = StateMarkSize.width

    init(_ mark: StateMark) {
        self.mark = mark
    }

    var body: some View {
        Image(symbol: mark.symbol)
            .font(.rowMark)
            .foregroundStyle(mark.colour)
            .frame(minWidth: width, alignment: .leading)
            .accessibilityHidden(true)
    }
}

extension View {
    /// Sets what stands under the words of a `StateMarkRow` in line with them: at the leading edge at the accessibility
    /// text sizes, where the mark stands over the words.
    func underTheWordsOfAMark() -> some View {
        modifier(UnderTheWords())
    }
}

private struct UnderTheWords: ViewModifier {
    @ScaledMetric(relativeTo: .title3) private var width = StateMarkSize.width
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        content.padding(.leading, textSize.isAccessibilitySize ? 0 : width + Spacing.medium)
    }
}
