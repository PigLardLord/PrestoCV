import SwiftUI

/// Where a notice leads: the action of the row under it, and how many things wait there, nil when there is no count.
struct NoticeLead {
    let action: NoticeAction
    let count: Int?

    init(_ action: NoticeAction, count: Int?) {
        self.action = action
        self.count = count
    }
}

/// The row of a notice that goes on: its words, the count in grey, and a chevron, as wide as the card. VoiceOver reads
/// the action's label with the count, and Voice Control takes the words on screen too.
struct NoticeLeadRow: View {
    private let lead: NoticeLead

    init(_ lead: NoticeLead) {
        self.lead = lead
    }

    var body: some View {
        let row = PageRow(
            title: String(localized: lead.action.title), line: nil, level: count, action: lead.action.perform
        )
        .buttonStyle(.plain)
        .accessibilityLabel(Text(lead.action.label ?? lead.action.title))
        .accessibilityValue(count ?? Text(verbatim: ""))
        .accessibilityInputLabels(lead.action.inputLabels.map { Text($0) })
        if let identifier = lead.action.identifier {
            row.accessibilityIdentifier(identifier)
        } else {
            row
        }
    }

    private var count: Text? {
        lead.count.map { Text($0, format: .number).figure() }
    }
}
