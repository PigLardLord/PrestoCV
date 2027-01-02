import PrestoCVPresentation
import SwiftUI

/// The page of one row on a narrow screen: its title over the save status, as in the editor's bar (#698), the row's
/// fields in groups, and the row that deletes it. A row with something in it goes only once the person confirms, in a
/// question that comes from that button. The row just added takes the focus in its first field, and VoiceOver's focus
/// goes back to the field Done closed once the keyboard is gone (#479). The editor opens and closes the page; the page
/// shows the row.
struct EntryPage: View {
    @Bindable var editor: EditorViewModel
    let entry: EditorEntry
    /// The example phrases of the person's trade, for a job; nil for a CV that has none.
    let examples: PhraseExamplesViewModel?
    @FocusState private var focus: RowFocus?
    @AccessibilityFocusState private var spoken: RowFocus?
    /// The field VoiceOver goes back to once Done has put the keyboard away.
    @State private var afterDone = AfterDone<RowFocus>()

    /// The focuses of the row's fields: the keyboard's and VoiceOver's.
    private var fieldFocus: FieldFocus<RowFocus> {
        FieldFocus(keyboard: $focus, voiceOver: $spoken)
    }

    var body: some View {
        // The title and the identifier are on a stack around the form and its Done bar, as in the editor: on the form
        // itself they took the Done button out of the hit test at the largest text size
        VStack(spacing: 0) {
            form
        }
        .navigationTitle(Text(entry.section.entryWords.title))
        .saveStatusTitle(Text(entry.section.entryWords.title), of: editor)
        .inlineNavigationTitle()
        // Holding its children: an identifier alone would replace the Done button's own
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("editor.entry.page")
    }

    private var form: some View {
        ScrollViewReader { proxy in
            page
                .leadsToReviewed(editor)
                // A field under the fold is on screen only once the form scrolls to it, and then takes the focus
                .task(id: editor.spotToShow) {
                    guard case .row(_, let row, let field) = editor.spotToShow?.place, row == entry.row else { return }
                    proxy.scrollTo(RowFocus(row: row, field: field))
                }
        }
    }

    private var page: some View {
        Form {
            SaveStatusInForm(isBrief: editor.saveStatus.isBrief) {
                SaveStatusLine(status: editor.saveStatus)
            }
            fields
            // Last, on its own, in the middle of its row, as the board draws it
            Section {
                ActionRow(entry.section.entryWords.delete, sign: .remove) {
                    editor.removeRow(in: entry.section, id: entry.row)
                }
                .accessibilityIdentifier("editor.entry.delete")
                // On the button, not on the form: on an iPhone the question is a popover from the view that holds it
                .confirmationDialog(
                    Text("editor.row.delete.title \(removalName)"), isPresented: asksToRemove, titleVisibility: .visible
                ) {
                    Button("editor.row.delete", role: .destructive) { editor.confirmRemoval() }
                    Button("editor.cancel", role: .cancel) { editor.cancelRemoval() }
                } message: {
                    Text("editor.row.delete.message")
                }
            }
        }
        .formStyle(.grouped)
        .readableScrollContent()
        .doneAboveTheKeyboard("editor.done", focus: DoneFields(typing: focus, in: fieldFocus), afterDone: $afterDone)
        // A problem with a field's text is named once the person leaves it, as in the form
        .onChange(of: focus) { left, _ in
            if let left { editor.fieldWasLeft(left.field, row: left.row) }
        }
        .task(id: editor.addedRow) {
            guard editor.addedRow == entry.row else { return }
            focus = RowFocus(row: entry.row, field: entry.section.firstField)
            editor.rowWasShown()
        }
    }

    /// The row's fields, while the row is in its section: once it goes, the editor closes the page.
    @ViewBuilder
    private var fields: some View {
        let rowFields = RowFields(row: entry.row, focus: fieldFocus)
        switch entry.section {
        case .experiences:
            if let row = editor.content.experiences[row: entry.row] {
                JobFields(editor: editor, row: row, examples: examples, fields: rowFields, onPage: true)
            }
        case .education:
            if let row = editor.content.education[row: entry.row] {
                DegreeFields(editor: editor, row: row, fields: rowFields, onPage: true)
            }
        case .languages:
            if let row = editor.content.languages[row: entry.row] {
                LanguageFields(editor: editor, row: row, fields: rowFields, onPage: true)
            }
        case .certifications:
            if let row = editor.content.certifications[row: entry.row] {
                CertificationFields(editor: editor, row: row, fields: rowFields, onPage: true)
            }
        case .profiles:
            if let row = editor.content.profiles[row: entry.row] {
                ProfileFields(editor: editor, row: row, fields: rowFields, onPage: true)
            }
        case .skills, .interests:
            // Their rows stay in the form: the editor opens no page for them
            EmptyView()
        }
    }

    /// The name of the row the editor asks about, in the question.
    private var removalName: String {
        (editor.pendingRemoval?.name ?? .placeholder(entry.section)).words
    }

    /// Whether the editor waits for the person to confirm the removal of this row here, on its page.
    private var asksToRemove: Binding<Bool> {
        Binding {
            editor.asksToRemove(row: entry.row, onItsPage: true)
        } set: { shown in
            if !shown { editor.cancelRemoval() }
        }
    }
}

private extension EditorSection {
    /// The words of a row's page: its title and its delete button (R13). A skill and an interest have no page.
    var entryWords: (title: LocalizedStringResource, delete: LocalizedStringResource) {
        switch self {
        case .experiences: ("editor.entry.title.experience", "editor.entry.delete.experience")
        case .education: ("editor.entry.title.education", "editor.entry.delete.education")
        case .languages: ("editor.entry.title.language", "editor.entry.delete.language")
        case .certifications: ("editor.entry.title.certification", "editor.entry.delete.certification")
        case .profiles: ("editor.entry.title.profile", "editor.entry.delete.profile")
        case .skills: ("editor.section.skills", "editor.row.delete")
        case .interests: ("editor.section.interests", "editor.row.delete")
        }
    }
}
