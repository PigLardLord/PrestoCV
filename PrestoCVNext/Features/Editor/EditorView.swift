import PrestoCVPresentation
import SwiftUI

/// The open CV. Its name shows once, as the screen's large title, which moves into the bar as the form scrolls, or in the
/// bar from the start while a notice stands above the form. The
/// form is one form in the order the PDF shows it. It is stored by itself as the person types, and its first line says
/// where the text stands. Export shows once the CV is open. While the text cannot be stored as it is, a notice above the
/// form says what to do and offers the ways out (#402, decision 8). Under it, the draft of an import says what to check
/// and copy, and opens its review (#404). The editor waits while the CV is read, and says so when it cannot be read,
/// with a way to close it. VoiceOver is told of each change in one announcement, queued after what it is saying: where
/// the status settled and, while the person cannot leave, what to do and the ways on (`SaveStatus.spoken(in:)`), then
/// the problems met that the status does not name. A row the person adds comes into view, and its first field takes the
/// focus; while the focus stays in it, it stays in view when the keyboard rises. Done puts the keyboard away, and once
/// it is gone VoiceOver's focus goes back to the field Done closed (#479). On a narrow screen a job, a study, a
/// language, a certification and a profile open on a page of their own.
struct EditorView: View {
    @Bindable var editor: EditorViewModel
    /// The CV's name as the list shows it, or "New CV" for a draft: the screen's title, shown nowhere else.
    let title: Text
    /// The review of the import whose draft this is, nil for any other CV.
    let review: ImportReviewViewModel?
    /// Opens the export of this CV.
    let export: () -> Void
    /// Closes the editor without storing its text.
    let discard: () -> Void
    @FocusState private var focus: EditorField?
    @FocusState private var rowFocus: RowFocus?
    @AccessibilityFocusState private var spokenDetail: EditorField?
    @AccessibilityFocusState private var spokenRow: RowFocus?
    /// The detail or the row's field VoiceOver goes back to once Done has put the keyboard away.
    @State private var afterDone = AfterDone<FieldOfTwoKinds<EditorField, RowFocus>>()
    /// The row just added, while the focus is in it: the only row the form brings back into view when its room shrinks.
    @State private var newRow: RowID?
    /// The editor's height, for the notices' cap where the form is short of room.
    @State private var height: Double = 0
    @Environment(\.locale) private var locale

    /// The focuses of the details' fields: the keyboard's and VoiceOver's.
    private var detailFieldFocus: FieldFocus<EditorField> {
        FieldFocus(keyboard: $focus, voiceOver: $spokenDetail)
    }

    /// The focuses of the rows' fields: the keyboard's and VoiceOver's.
    private var rowFieldFocus: FieldFocus<RowFocus> {
        FieldFocus(keyboard: $rowFocus, voiceOver: $spokenRow)
    }

    var body: some View {
        content
            .navigationTitle(title)
            // While a notice stands above the form the title stays small: the bar loses a large title that the form's
            // scrolling by the keyboard collapsed once the notice pushes the form down, and shows it again only after a pull
            .detailNavigationTitle(large: !editor.saveStatus.blocksLeaving)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("shell.detail.opened")
            .task { await editor.load() }
            // A narrow screen opens a job, a study and the like on a page of its own
            .onNarrowScreen { editor.layoutChanged(isNarrow: $0) }
            .announce(editor.announcement, sentences: { $0.sentences(in: locale) }) { editor.announcementWasTold($0) }
    }

    @ViewBuilder
    private var content: some View {
        switch editor.opening {
        case .opening:
            LoadingView("editor.opening")
        case .missing:
            EmptyStateView(
                symbol: "doc.questionmark",
                title: "editor.missing.title",
                message: "editor.missing.message",
                actions: editor.opening.actions.map(openingAction)
            )
        case .failed:
            EmptyStateView(
                symbol: "exclamationmark.triangle",
                title: "editor.failed.title",
                message: "editor.failed.message",
                actions: editor.opening.actions.map(openingAction)
            )
        case .open:
            VStack(spacing: 0) {
                EditorNotices(editor: editor, review: review, editorHeight: height, discard: discard)
                form
            }
            .onGeometryChange(for: Double.self) { Double($0.size.height) } action: { height = $0 }
        }
    }

    /// The button of a way on while the CV is not open, in the look of its emphasis: reading again filled.
    private func openingAction(_ action: OpeningAction) -> NoticeAction {
        let look = action.emphasis.look
        return switch action {
        case .retry:
            NoticeAction("editor.action.retry", actionIdentifier: "editor.retryOpening", emphasis: look) {
                Task { await editor.load() }
            }
        case .close:
            NoticeAction("editor.action.close", actionIdentifier: "editor.close", emphasis: look, perform: discard)
        }
    }

    private var form: some View {
        ScrollViewReader { proxy in
            Form {
                Section {
                    SaveStatusLine(status: editor.saveStatus)
                }
                DetailsSection(editor: editor, focus: detailFieldFocus)
                ExperienceSection(editor: editor, focus: rowFieldFocus)
                EducationSection(editor: editor, focus: rowFieldFocus)
                SkillsSection(editor: editor, focus: rowFieldFocus)
                LanguagesSection(editor: editor, focus: rowFieldFocus)
                CertificationsSection(editor: editor, focus: rowFieldFocus)
                ProfilesSection(editor: editor, focus: rowFieldFocus)
                InterestsSection(editor: editor, focus: rowFieldFocus)
            }
            .formStyle(.grouped)
            .readableScrollContent()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: export) {
                        Label("editor.export", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("editor.export")
                }
            }
            .editRowsButton(editsRows: editor.editsRows)
            // The Done bar and the keyboard take their room only after the focus lands in a new row, so a new row
            // near the bottom (a new skill goes last) would stay under them: once the room the form shows its rows in
            // shrinks, that row comes into view. The room is read from the form's scroll view, after it has taken the
            // bar and the keyboard into its insets: the view's own size changes first, and a scroll to the row from
            // there still counts the old inset and does not move. Only the bottom inset counts, and only a change of a
            // point or more (`EditorChrome.roomShrank`): the top one grows whenever the name grows large again as the
            // person scrolls back up, and the bottom one wobbles by a fraction of a point meanwhile; a scroll to the
            // row from there would undo theirs. A row the person taps is the system's to keep in view; a row taller
            // than the room left would be scrolled to its top, away from the field being typed in
            .onScrollGeometryChange(for: Double.self) { geometry in
                Double(geometry.containerSize.height - geometry.contentInsets.bottom)
            } action: { old, new in
                if EditorChrome.roomShrank(from: old, to: new), let row = newRow, rowFocus?.row == row {
                    withAnimation { proxy.scrollTo(row) }
                }
            }
            .doneAboveTheKeyboard(
                "editor.done",
                focus: DoneFields(typing: focus, in: detailFieldFocus), DoneFields(typing: rowFocus, in: rowFieldFocus),
                afterDone: $afterDone
            )
            // A problem with a field's text is named once the person leaves it, never while they type
            .onChange(of: focus) { left, _ in
                if let left { editor.fieldWasLeft(left) }
            }
            // The same for a row's field; a period is left from either of its years
            .onChange(of: rowFocus) { left, now in
                if let left { editor.fieldWasLeft(left.field, row: left.row) }
                if now?.row != newRow { newRow = nil }
            }
            // The row itself takes the focus once it is on screen (EditorRowView)
            .onChange(of: editor.addedRow) { _, added in
                if let added {
                    newRow = added
                    withAnimation { proxy.scrollTo(added) }
                }
            }
            .navigationDestination(item: openedEntry) { entry in
                EntryPage(editor: editor, entry: entry)
            }
        }
    }

    /// The row whose page is open; going back to the form closes it.
    private var openedEntry: Binding<EditorEntry?> {
        Binding {
            editor.openedEntry
        } set: { entry in
            if entry == nil { editor.closeEntry() }
        }
    }
}
