import SwiftUI

/// What stands before the words of a `StateMarkCardRow`.
enum StateMarkCardLead {
    /// Where a thing the person chose stands
    case mark(StateMark)
    /// A symbol on a tile, for something the app proposes
    case tile(Symbol, TileColour)
}

/// One row of a `StateMarkCard`: a mark or a tile, a title over a line, and what its small button does.
struct StateMarkCardRow {
    let lead: StateMarkCardLead
    let title: LocalizedStringResource
    let line: LocalizedStringResource
    let action: NoticeAction

    init(
        _ lead: StateMarkCardLead, title: LocalizedStringResource, line: LocalizedStringResource, action: NoticeAction
    ) {
        self.lead = lead
        self.title = title
        self.line = line
        self.action = action
    }
}

/// A card that says of things chosen or proposed where they stand, such as the phrases that wait for a value and the
/// corrections to decide in the export (#720, #993): a row for each, with its mark, a title over a line, and at the far
/// side the small button that leads to it. The rows of one card, never two cards one after the other. At the
/// accessibility text sizes the pieces of a row stand one under the other. VoiceOver reads the words of a row, then its
/// button.
struct StateMarkCard: View {
    private let rows: [StateMarkCardRow]

    init(_ rows: [StateMarkCardRow]) {
        self.rows = rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ForEach(rows.indices, id: \.self) { index in
                if index > 0 {
                    Divider()
                }
                StateMarkCardLine(row: rows[index])
            }
        }
        .card()
        .accessibilityElement(children: .contain)
    }
}

private struct StateMarkCardLine: View {
    let row: StateMarkCardRow

    var body: some View {
        SideBySide(.tileAndWords) {
            switch row.lead {
            case .mark(let mark): StateMarkImage(mark)
            case .tile(let symbol, let colour): SymbolTile(symbol, colour: colour, size: .notice)
            }
            VStack(alignment: .leading) {
                WholeWordsText(row.title)
                    .font(.lead)
                WholeWordsText(row.line)
                    .font(.detail)
                    .foregroundStyle(Color.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            button
        }
    }

    @ViewBuilder
    private var button: some View {
        let action = row.action
        let base = MiniButton(action.title, emphasis: action.emphasis, action: action.perform)
            .accessibilityLabel(Text(action.label ?? action.title))
            .accessibilityInputLabels(action.inputLabels.map { Text($0) })
        if let identifier = action.identifier {
            base.accessibilityIdentifier(identifier)
        } else {
            base
        }
    }
}
