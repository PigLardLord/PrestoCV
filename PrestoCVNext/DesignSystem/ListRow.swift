import SwiftUI

/// A row of a list whose selection takes the tap: a title over a line of detail, then a note in small print and the
/// line of a status, each when the caller gives one. The row takes the width it is given with its texts at the leading
/// edge, it is at least as tall as a tap target, and VoiceOver reads it as one element, the title first. The caller
/// gives the words; the actions, the menu, the swipes and the accessibility identifier stay with the caller.
///
/// The title and the detail are the person's own text, so they are shown as written; a detail that is empty takes no
/// line. The note is a string resource, which a `Text` looks up in the language the screen shows, the language the
/// screen formats its own words in (`ListRowTests`). The lines under the title are in the hierarchical grey
/// (`.secondary`), as the CV list drew them before this row existed: the row changes nothing the list shows (#694).
struct ListRow: View {
    private let title: String
    private let detail: String
    private let note: LocalizedStringResource?
    private let status: StatusLine?

    init(_ title: String, detail: String, note: LocalizedStringResource?, status: StatusLine?) {
        self.title = title
        self.detail = detail
        self.note = note
        self.status = status
    }

    var body: some View {
        VStack(alignment: .leading) {
            Text(verbatim: title)
                .font(.bodyText)
            if !detail.isEmpty {
                Text(verbatim: detail)
                    .font(.detail)
                    .foregroundStyle(.secondary)
            }
            if let note {
                Text(note)
                    .font(.note)
                    .foregroundStyle(.secondary)
            }
            if let status {
                status
            }
        }
        .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
