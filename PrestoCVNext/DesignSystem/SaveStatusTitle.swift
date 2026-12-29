import SwiftUI

/// The title of the bar over a page whose work is stored as the person types, such as the open CV (#696): the page's
/// name, small and semibold on one line, cut with "…" when it is longer, and under it where the work stands, in small
/// secondary words after a mark. `saveStatusTitle(_:status:isBrief:mark:statusIdentifier:voiceOver:)` puts it in the
/// bar's principal place.
///
/// The bar's height does not grow with the text, so the piece follows the text size only up to the size of the system's
/// own bar titles, and offers the large content viewer. The status shows here only while the bar can hold it
/// (`barHoldsTheStatus(isBrief:textSize:)`): a brief status, below the accessibility text sizes. Otherwise the bar
/// shows the name alone, and `SaveStatusInForm` shows the status in the form, in full. A change of status cross-fades
/// (`Motion.statusChange`), and shows at once when the person asked for less motion.
///
/// VoiceOver reads the name, then the status, as the bar shows them. The words say what the mark says, so the colour is
/// never the only sign. The words stay a text of their own, with the identifier the caller gives: with the name and
/// the status combined into one element, UI tests found that identifier on an element whose label was not the words. A
/// page can move VoiceOver to the name, such as when the button it was on goes away.
struct SaveStatusTitle: View {
    /// The mark in front of the status's words.
    enum Mark: Hashable, Sendable {
        /// A save under way: turning arrows in the secondary colour
        case saving
        /// Work the store holds: a tick in `savedMark`
        case saved
    }

    private let title: Text
    private let status: LocalizedStringResource
    private let showsStatus: Bool
    private let mark: Mark?
    private let statusIdentifier: String
    private let voiceOver: AccessibilityFocusState<Bool>.Binding?

    /// `status` is the status's words, `showsStatus` whether the bar holds them
    /// (`barHoldsTheStatus(isBrief:textSize:)`), `mark` the mark in front of them, if any, and `voiceOver` moves
    /// VoiceOver to the name.
    fileprivate init(
        _ title: Text, status: LocalizedStringResource, showsStatus: Bool, mark: Mark?, statusIdentifier: String,
        voiceOver: AccessibilityFocusState<Bool>.Binding?
    ) {
        self.title = title
        self.status = status
        self.showsStatus = showsStatus
        self.mark = mark
        self.statusIdentifier = statusIdentifier
        self.voiceOver = voiceOver
    }

    /// Whether the bar holds the status under the title: a brief one, below the accessibility text sizes. Where it does
    /// not, the form shows the status (`SaveStatusInForm`), so that the words show in one place at a time.
    static func barHoldsTheStatus(isBrief: Bool, textSize: DynamicTypeSize) -> Bool {
        isBrief && !textSize.isAccessibilitySize
    }

    var body: some View {
        VStack(spacing: 0) {
            if let voiceOver {
                name
                    .accessibilityFocused(voiceOver)
            } else {
                name
            }
            if showsStatus {
                HStack(spacing: Spacing.tight) {
                    markImage
                        .accessibilityHidden(true)
                    Text(status)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .accessibilityIdentifier(statusIdentifier)
                }
                .font(.barStatus)
            }
        }
        .motion(.statusChange, value: StatusShown(words: status.key, mark: mark, isShown: showsStatus))
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .contain)
        .accessibilityShowsLargeContentViewer()
    }

    private var name: some View {
        title
            .font(.barTitle)
            .lineLimit(1)
    }

    @ViewBuilder
    private var markImage: some View {
        switch mark {
        case .saving:
            Image(symbol: .saving)
                .foregroundStyle(.secondary)
        case .saved:
            Image(symbol: .done)
                .foregroundStyle(Color.savedMark)
        case nil:
            EmptyView()
        }
    }
}

/// What the bar shows of the status, whose every change cross-fades.
private struct StatusShown: Equatable {
    let words: String
    let mark: SaveStatusTitle.Mark?
    let isShown: Bool
}

extension View {
    /// Puts `SaveStatusTitle` in the principal place of the page's bar: the page's name over its save status, whose
    /// words are `status`, `isBrief` when they are a few words rather than a sentence that explains a problem, after
    /// `mark`. The text size that decides whether the bar holds the status is the page's, read here, outside the bar,
    /// as `SaveStatusInForm` reads it: a bar may cap the text size its own content reads, and at the accessibility
    /// sizes the status would then show in the bar and in the form at once (#696). A page that moves VoiceOver to the
    /// name gives its focus as `voiceOver`.
    func saveStatusTitle(
        _ title: Text, status: LocalizedStringResource, isBrief: Bool, mark: SaveStatusTitle.Mark?,
        statusIdentifier: String, voiceOver: AccessibilityFocusState<Bool>.Binding? = nil
    ) -> some View {
        modifier(
            SaveStatusTitlePlace(
                title: title, status: status, isBrief: isBrief, mark: mark, statusIdentifier: statusIdentifier,
                voiceOver: voiceOver))
    }
}

/// The page's text size, read outside the bar, and the title it decides in the bar.
private struct SaveStatusTitlePlace: ViewModifier {
    let title: Text
    let status: LocalizedStringResource
    let isBrief: Bool
    let mark: SaveStatusTitle.Mark?
    let statusIdentifier: String
    let voiceOver: AccessibilityFocusState<Bool>.Binding?
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .principal) {
                SaveStatusTitle(
                    title, status: status,
                    showsStatus: SaveStatusTitle.barHoldsTheStatus(isBrief: isBrief, textSize: textSize), mark: mark,
                    statusIdentifier: statusIdentifier, voiceOver: voiceOver)
            }
        }
    }
}

/// The save status as the form's first section, where the bar cannot hold it (`SaveStatusTitle.barHoldsTheStatus`): at
/// the accessibility text sizes, and while the status is a sentence that explains a problem. Otherwise it shows
/// nothing, and the form starts with its next section. The caller gives the line, such as the status's words in the
/// look of a footer.
struct SaveStatusInForm<Line: View>: View {
    private let isBrief: Bool
    private let line: Line
    @Environment(\.dynamicTypeSize) private var textSize

    init(isBrief: Bool, @ViewBuilder line: () -> Line) {
        self.isBrief = isBrief
        self.line = line()
    }

    var body: some View {
        if !SaveStatusTitle.barHoldsTheStatus(isBrief: isBrief, textSize: textSize) {
            Section {
                line
            }
        }
    }
}
