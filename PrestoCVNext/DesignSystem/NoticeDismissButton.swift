import SwiftUI

/// The button that hides a notice card: an X alone on a small round backing, at the card's top trailing corner, level
/// with its tile. Its tap target is a full tap target on each side. A symbol alone says nothing to VoiceOver, so it
/// reads the action's label, or its title ("Hide"), and Voice Control takes both; the identifier is the action's.
///
/// The X is small on purpose, so it stops growing at the largest of the usual text sizes; at the accessibility sizes a
/// long press shows it large, as `OverlayIconButton` does.
struct NoticeDismissButton: View {
    private let action: NoticeAction

    init(_ action: NoticeAction) {
        self.action = action
    }

    var body: some View {
        let button = Button(action: action.perform) {
            Image(symbol: .close)
                .font(.noteStrong)
                .foregroundStyle(Color.secondary)
                .frame(width: TileSide.notice, height: TileSide.notice)
                .background(.fill.tertiary, in: Circle())
                .frame(width: TapTarget.minimumHeight, height: TapTarget.minimumHeight, alignment: .topTrailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(action.label ?? action.title))
        .accessibilityInputLabels(action.inputLabels.map { Text($0) })
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityShowsLargeContentViewer()
        if let identifier = action.identifier {
            button.accessibilityIdentifier(identifier)
        } else {
            button
        }
    }
}
