import PrestoCVPresentation
import SwiftUI

/// Where the person types in a row: the row, by its id, and the field; in a period, the year of its start or of its end.
struct RowFocus: Hashable {
    let row: RowID
    let field: EditorField
    var isEnd = false
}

/// A section of rows: its header, with the section's tile and the count of its rows (`SectionLook`), its rows, each in
/// a `ForEach` over its id, and the row that adds one, below them, as wide as its words with a green plus (#696). A row shows its fields in place, or, where the editor says the section's rows open
/// on a page of their own, a line that opens it. A section with a row says under its rows how to move or delete one (on
/// iOS, where the menu's Reorder turns edit mode on). A row moves by a drag (on iOS only in edit mode), which the
/// editor takes as a move of the section's rows; a section with one row shows no handle. In edit mode each row shows
/// the system's delete control, which `onDelete` turns on: a tap on it opens the row to the Delete of its swipe (iOS 26
/// and 27), so the row goes as a swipe makes it go. A delete the system reports by places goes to the editor, which
/// finds the rows' ids before it removes any. The editor adds, opens, moves and removes the rows; the section only
/// shows them. A section whose rows show as chips comes here only while they are reordered, and adds none meanwhile.
struct RowsSection<Row: Identifiable, Fields: View>: View where Row.ID == RowID {
    let editor: EditorViewModel
    let section: EditorSection
    let rows: [Row]
    /// What the row is called where the person must tell it from the others.
    let name: (Row) -> RowName
    /// What the line of a row that opens on a page shows; nil for a section whose rows always show in place.
    let summary: ((Row) -> EntrySummary)?
    let focus: FieldFocus<RowFocus>
    @ViewBuilder let fields: (Row, RowFields) -> Fields

    var body: some View {
        Section {
            ForEach(rows) { row in
                let rowName = name(row).words
                EditorRowView(editor: editor, section: section, id: row.id, name: rowName, focus: focus.keyboard) {
                    if editor.showsOnAPage(section), let summary {
                        EntryRow(section: section, summary: summary(row), name: rowName) {
                            editor.openEntry(in: section, id: row.id)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: Spacing.medium) {
                            fields(row, RowFields(row: row.id, focus: focus))
                        }
                        .padding(.vertical, Spacing.small)
                    }
                }
                .rowMoves(when: editor.canReorderRows(in: section))
            }
            .onMove { offsets, destination in
                editor.moveRows(in: section, from: offsets, to: destination)
            }
            .onDelete { offsets in
                editor.removeRows(in: section, at: offsets)
            }
            // Rows that stand in for chips show no field, so a row added here could not be named
            if !section.showsAsChips {
                ActionRow(section.words.add, sign: .add) {
                    editor.addRow(to: section)
                }
                .accessibilityIdentifier("editor.add.\(section)")
                .takesReviewed(section)
                .id(section)
            }
        } header: {
            EditorFormSection(section).header(count: editor.count(of: EditorFormSection(section)))
                .accessibilityIdentifier("editor.header.\(section)")
        } footer: {
            if editor.showsEditHint(in: section) {
                Text("editor.rows.hint")
                    .accessibilityIdentifier("editor.rows.hint.\(section)")
                    .whereRowsMoveInEditMode()
            }
        }
    }
}

/// One row: its fields together, or the line that opens its page. Move up, Move down and Delete are in its context menu
/// and among the actions of VoiceOver, named after the row; a move shows only where the row can go. Delete is behind a
/// swipe too, which the delete control of edit mode opens, and a row with something in it goes only once the person
/// confirms, here unless its page is open. The row just added takes the focus in its first field, where its
/// fields show in place.
struct EditorRowView<Content: View>: View {
    let editor: EditorViewModel
    let section: EditorSection
    let id: RowID
    let name: String
    let focus: FocusState<RowFocus?>.Binding
    @ViewBuilder let content: Content

    var body: some View {
        content
            .contextMenu {
                if canMove(by: -1) {
                    Button("editor.row.moveUp.named \(name)", symbol: .moveUp) { move(by: -1) }
                }
                if canMove(by: 1) {
                    Button("editor.row.moveDown.named \(name)", symbol: .moveDown) { move(by: 1) }
                }
                Button("editor.row.delete.named \(name)", symbol: .delete, role: .destructive, action: remove)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                // No destructive role: it would take the row off the screen before the person confirms
                Button("editor.row.delete", symbol: .delete, action: remove)
                    .tint(.destructiveFill)
            }
            // The row is not an accessibility element of its own, so SwiftUI gives this action to each field and menu of
            // the row, where VoiceOver lands. A containing element (`.accessibilityElement(children: .contain)`) would keep
            // the action on the row and take it off the fields. A move the row cannot make is no action at all.
            .accessibilityActions {
                if canMove(by: -1) {
                    Button("editor.row.moveUp.named \(name)") { move(by: -1) }
                }
                if canMove(by: 1) {
                    Button("editor.row.moveDown.named \(name)") { move(by: 1) }
                }
            }
            .accessibilityAction(named: Text("editor.row.delete.named \(name)"), remove)
            .confirmationDialog(Text("editor.row.delete.title \(name)"), isPresented: asksToRemove, titleVisibility: .visible) {
                Button("editor.row.delete", role: .destructive) { editor.confirmRemoval() }
                Button("editor.cancel", role: .cancel) { editor.cancelRemoval() }
            } message: {
                Text("editor.row.delete.message")
            }
            .task(id: editor.addedRow) {
                guard editor.addedRow == id, !editor.showsOnAPage(section) else { return }
                focus.wrappedValue = RowFocus(row: id, field: section.firstField)
                editor.rowWasShown()
            }
    }

    private func remove() {
        editor.removeRow(in: section, id: id)
    }

    /// Whether the row can move `offset` places, up for a negative offset: the editor decides.
    private func canMove(by offset: Int) -> Bool {
        editor.canMoveRow(in: section, id: id, by: offset)
    }

    private func move(by offset: Int) {
        editor.moveRow(in: section, id: id, by: offset)
    }

    /// Whether the editor waits for the person to confirm the removal of this row here, not on its page.
    private var asksToRemove: Binding<Bool> {
        Binding {
            editor.asksToRemove(row: id, onItsPage: false)
        } set: { shown in
            if !shown { editor.cancelRemoval() }
        }
    }
}

/// The fields of one row, each bound to it by the row's id and focused as the pair of the row and the field. Its
/// accessibility identifier is the field's name. It builds views, so it lives on the main actor as they do.
@MainActor
struct RowFields {
    let row: RowID
    let focus: FieldFocus<RowFocus>

    /// `note` is what the person should know about the text, once the editor names a problem with it.
    func line(
        _ label: LocalizedStringResource, _ text: Binding<String>, _ field: EditorField, note: LocalizedStringResource? = nil
    ) -> some View {
        RowLineField(label, text: text, focus: focus, as: RowFocus(row: row, field: field), note: note)
            .fieldInput(field.input)
            .accessibilityIdentifier("editor.field.\(field)")
            .takesReviewed(field, row: row) { focus.take(RowFocus(row: row, field: field)) }
            .id(RowFocus(row: row, field: field))
    }

    func paragraph(_ label: LocalizedStringResource, _ text: Binding<String>, _ field: EditorField) -> some View {
        ParagraphField(label, text: text, focus: focus, as: RowFocus(row: row, field: field))
            .fieldInput(field.input)
            .accessibilityIdentifier("editor.field.\(field)")
    }
}

extension RowName {
    /// The row's name as the person reads it: its text, or what a row of its section with none is called (R13).
    var words: String {
        switch self {
        case .text(let text): text
        case .placeholder(let section): String(localized: section.words.unnamed)
        }
    }
}

extension EditorSection {
    /// The field that takes the focus when a row of the section is added.
    var firstField: EditorField {
        switch self {
        case .experiences: .experienceRole
        case .education: .educationDegree
        case .skills: .skillName
        case .languages: .language
        case .certifications: .certificationName
        case .profiles: .profilePlatform
        case .interests: .interest
        }
    }
}

private extension EditorSection {
    /// The words of the section: its add button, and what a row with no name is called (R13). Its title is in
    /// `SectionLook`, with the summary's.
    var words: (add: LocalizedStringResource, unnamed: LocalizedStringResource) {
        switch self {
        case .experiences: ("editor.add.experience", "editor.unnamed.experience")
        case .education: ("editor.add.education", "editor.unnamed.education")
        case .skills: ("editor.add.skill", "editor.unnamed.skill")
        case .languages: ("editor.add.language", "editor.unnamed.language")
        case .certifications: ("editor.add.certification", "editor.unnamed.certification")
        case .profiles: ("editor.add.profile", "editor.unnamed.profile")
        case .interests: ("editor.add.interest", "editor.unnamed.interest")
        }
    }
}

/// A field of one line of a row. At the accessibility text sizes it wraps and takes the return key as a line break; the
/// text it keeps is what `FieldEntry` says, so the return key ends the entry and the field is made anew, to show the
/// text as it was (as the details do).
private struct RowLineField: View {
    private let label: LocalizedStringResource
    @Binding private var text: String
    private let focus: FieldFocus<RowFocus>
    private let name: RowFocus
    private let note: LocalizedStringResource?
    /// How many times the return key made the field anew, since a field that wraps shows its line break until then.
    @State private var refreshed = 0
    /// What the field was handed last, since a field can hand the same text over twice.
    @State private var entries = FieldEntries()

    init(
        _ label: LocalizedStringResource, text: Binding<String>, focus: FieldFocus<RowFocus>, as name: RowFocus,
        note: LocalizedStringResource?
    ) {
        self.label = label
        _text = text
        self.focus = focus
        self.name = name
        self.note = note
    }

    var body: some View {
        LabeledField(label, text: entry, focus: focus, as: name, note: note, refreshed: refreshed)
    }

    private var entry: Binding<String> {
        Binding {
            text
        } set: { new in
            switch entries.entry(new, after: text, in: name.field) {
            case .text(let kept):
                text = kept
            case .returnKey:
                refreshed += 1
                focus.keyboard.wrappedValue = nil
            }
        }
    }
}
