import PrestoCVPresentation
import SwiftUI

/// A CV of the list (#694): a small picture of its page, the label of the CV, the person and the role under it, its
/// design and the time since the last save, and a mark when the import of the earlier version left some of its details
/// out (the report's view model says which). The CV saved last is a card, with its page larger and the buttons Export
/// PDF and Duplicate under it; the one CV of the list has its page large in the middle, with Edit and Export PDF. The
/// part that opens the CV is one element for VoiceOver, with the identifier the UI tests open a CV by; its actions are
/// in the context menu and among the actions of VoiceOver, in the order the view model gives; a swipe offers some of
/// them. Rename asks for the title in an alert, starting from the stored one; delete asks first and names the CV.
struct CVRowView: View {
    let list: CVListViewModel
    let row: CVRow
    let incomplete: Bool
    let form: CVRowForm
    /// Opens the CV, as a tap on it does: Edit of the one CV.
    let open: () -> Void
    /// Opens the CV, then its export: Export PDF of the card and of the one CV.
    let export: () -> Void
    @Environment(\.locale) private var locale
    @State private var renaming = false
    @State private var newTitle = ""
    @State private var deleting = false

    var body: some View {
        shape
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                ForEach(list.leadingSwipeActions, id: \.self) { action in swipeButton(action) }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                ForEach(list.trailingSwipeActions, id: \.self) { action in swipeButton(action) }
            }
            .alert(Text("list.rename.title"), isPresented: $renaming) {
                TextField("list.rename.field", text: $newTitle)
                Button("list.cancel", role: .cancel) {}
                Button("list.action.rename", action: rename)
            }
            .confirmationDialog(Text("list.delete.title \(row.label)"), isPresented: $deleting, titleVisibility: .visible) {
                Button("list.delete.confirm", role: .destructive, action: delete)
                Button("list.cancel", role: .cancel) {}
            } message: {
                Text("list.delete.message")
            }
    }

    @ViewBuilder
    private var shape: some View {
        switch form {
        case .row:
            openPart(.small)
        case .card:
            VStack(alignment: .leading, spacing: Spacing.medium) {
                openPart(.card)
                SideBySide(.rowParts) {
                    exportButton
                    QuietCapsuleButton(
                        "list.action.duplicate", symbol: .duplicate, label: "list.action.duplicate.label \(row.label)",
                        action: duplicate
                    )
                    .accessibilityIdentifier("list.card.duplicate")
                }
            }
            .card()
        case .onlyCV:
            VStack(spacing: Spacing.medium) {
                openPart(.large)
                SideBySide(.rowParts) {
                    QuietCapsuleButton(
                        "list.action.edit", symbol: .edit, label: "list.action.edit.label \(row.label)", action: open
                    )
                    .accessibilityIdentifier("list.card.edit")
                    exportButton
                }
            }
            .card()
        }
    }

    /// The part that opens the CV: its page and its words, one element for VoiceOver, with the actions of the row.
    private func openPart(_ size: PageThumbnailSize) -> some View {
        ListRow(
            row.label, detail: row.subtitle, note: savedNote, status: incompleteMark, leading: .page(row.pageLook, size)
        )
            .accessibilityIdentifier("shell.row")
            .accessibilityActions {
                ForEach(list.rowActions, id: \.self) { action in button(action) }
            }
            .contextMenu {
                ForEach(list.rowActions, id: \.self) { action in button(action) }
            }
    }

    private var exportButton: some View {
        QuietCapsuleButton(
            "list.action.export", symbol: .export, label: "list.action.export.label \(row.label)", action: export
        )
        .accessibilityIdentifier("list.card.export")
    }

    /// The design and the time since the last save, or the time alone when the design has no name; nothing before the
    /// first save
    private var savedNote: LocalizedStringResource? {
        guard let lastSaved = row.lastSaved else { return nil }
        let saved = sinceSaved(lastSaved)
        guard let code = row.look?.designName else { return "list.row.saved \(saved)" }
        var name = LocalizedStringResource(String.LocalizationValue(code))
        name.locale = locale
        let design = String(localized: name)
        return "list.row.lookSaved \(design) \(saved)"
    }

    /// The mark of a CV whose import left some of its details out
    private var incompleteMark: StatusLine? {
        incomplete ? StatusLine("list.row.incomplete", tone: .caution) : nil
    }

    // MARK: Actions

    /// The button of an action, for the context menu and for VoiceOver.
    @ViewBuilder
    private func button(_ action: RowAction) -> some View {
        switch action {
        case .duplicate:
            Button(action: duplicate) { Label("list.action.duplicate", symbol: .duplicate) }
        case .rename:
            Button(action: startRenaming) { Label("list.action.rename", symbol: .rename) }
        case .delete:
            Button(role: .destructive) { deleting = true } label: { Label("list.action.delete", symbol: .delete) }
        }
    }

    /// The button of an action in a swipe. Delete has no destructive role there: the list would take the row away before
    /// the person confirms.
    @ViewBuilder
    private func swipeButton(_ action: RowAction) -> some View {
        switch action {
        case .delete:
            Button { deleting = true } label: { Label("list.action.delete", symbol: .delete) }
                .tint(.destructiveFill)
        case .duplicate, .rename:
            button(action)
                .tint(.swipeFill)
        }
    }

    /// The copy is named after the label of the row, in the language the app shows (R13). The list gives the haptic
    /// once the store took the copy.
    private func duplicate() {
        let title = String(localized: "list.copy.title \(row.label)")
        Task { await list.duplicate(row.reference, title: title) }
    }

    private func startRenaming() {
        newTitle = row.title
        renaming = true
    }

    private func rename() {
        let title = newTitle
        Task { await list.rename(row.reference, to: title) }
    }

    private func delete() {
        Task { await list.delete(row.reference) }
    }

    /// "2 days ago", from the moment the list last read the time.
    private func sinceSaved(_ lastSaved: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.dateTimeStyle = .named
        formatter.formattingContext = .middleOfSentence
        return formatter.localizedString(for: lastSaved, relativeTo: list.now)
    }
}
