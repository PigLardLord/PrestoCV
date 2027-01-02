import PrestoCVPresentation
import SwiftUI

/// The open CV. Its name shows once, small in the middle of the bar, and under it where the text stands with the store
/// (#696): the form is stored by itself as the person types. Where the bar cannot hold the status, at the accessibility
/// text sizes or while the status explains a problem, the form's first line says it in full, or the notice above the
/// form while the text cannot be stored (`StatusNotice`). The form is one form in
/// the order the PDF shows it: the card of the person, which opens the page of the personal details, the summary, then
/// the sections of rows, each under a header with its tile and the count of its rows. The bar offers a menu, with
/// Rename, which opens the page of the personal details in the CV's title field, and Reorder, which turns on the rows'
/// edit mode until Done, and Export, its one filled button, once the CV is open. A row added and a row gone play a light
/// tap; a removal the person cancels plays nothing.
/// While the text cannot be stored as it is, a notice above the form says what to do and offers the ways out (#402,
/// decision 8). Under it, the draft of an import says what to check and copy, and opens its review (#404). The editor
/// waits while the CV is read, and says so when it cannot be read, with a way to close it. VoiceOver is told of each
/// change in one announcement, queued after what it is saying: where the status settled and, while the person cannot
/// leave, what to do and the ways on (`SaveStatus.spoken(in:)`), then the problems met that the status does not name. A
/// row the person adds comes into view, and its first field takes the focus; while the focus stays in it, it stays in
/// view when the keyboard rises. Done puts the keyboard away, and once it is gone VoiceOver's focus goes back to the
/// field Done closed (#479). On a narrow screen a job, a study, a language, a certification and a profile open on a
/// page of their own.
struct EditorView: View {
    @Bindable var editor: EditorViewModel
    /// The CV's name as the form holds it, or "New CV" for a draft with none: the screen's title, shown nowhere else.
    let title: Text
    /// The look of the CV's page on the card, as the list draws it; nil until it is known, such as for a draft.
    let pageLook: PageLook?
    /// The phrases for the person's trade, beside the CV (#720).
    let readyLines: ReadyLinesViewModel?
    /// The corrections proposed on the person's own texts (#993).
    let corrections: CorrectionsViewModel?
    /// The profile proposed from the person's answers to the coach (#993).
    let proposedProfile: ProfileProposalViewModel?
    /// The review of the import whose draft this is, nil for any other CV.
    let review: ImportReviewViewModel?
    /// Opens the export of this CV.
    let export: () -> Void
    /// The share that hangs from Export while the CV's page stands beside the form (#703); nil when none is open.
    let share: PDFShare?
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
            .inlineNavigationTitle()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("shell.detail.opened")
            .task { await editor.load() }
            // Read once the CV is open, and again when it has another language
            .task(id: readyLines?.occasion) { await readyLines?.load() }
            // The same for the corrections, and once a page over the form closes with a text just written
            .task(id: corrections?.occasion) { await corrections?.load() }
            .task(id: proposedProfile?.occasion) { await proposedProfile?.load() }
            // A narrow screen opens a job, a study and the like on a page of its own
            .onNarrowScreen { editor.layoutChanged(isNarrow: $0) }
            .tellsCopies(of: readyLines?.examples)
            .announce(editor.announcement, sentences: { $0.sentences(in: locale) }) { editor.announcementWasTold($0) }
    }

    @ViewBuilder
    private var content: some View {
        switch editor.opening {
        case .opening:
            LoadingView("editor.opening")
        case .missing:
            EmptyStateView(
                symbol: .missingDocument,
                title: "editor.missing.title",
                message: "editor.missing.message",
                actions: editor.opening.actions.map(openingAction)
            )
        case .failed:
            EmptyStateView(
                symbol: .alert,
                title: "editor.failed.title",
                message: "editor.failed.message",
                actions: editor.opening.actions.map(openingAction)
            )
        case .open:
            VStack(spacing: 0) {
                EditorNotices(editor: editor, review: review, editorHeight: height, discard: discard)
                form
            }
            .motion(.notice, value: review?.noticeKind)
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
                // A status that keeps the person here says its words in the notice above the form (`StatusNotice`)
                if !editor.saveStatus.blocksLeaving {
                    SaveStatusInForm(isBrief: editor.saveStatus.isBrief) {
                        SaveStatusLine(status: editor.saveStatus)
                    }
                }
                Section {
                    NameCard(
                        name: card.name, placeholder: "editor.card.placeholder", detail: card.professionalTitle,
                        lines: card.contacts.map { (symbol: $0.kind.symbol, text: $0.text) }, look: pageLook,
                        label: card.spoken(placeholder: String(localized: "editor.card.placeholder"))
                    ) {
                        editor.openDetails()
                    }
                    .accessibilityHint(Text("editor.card.hint"))
                    .accessibilityIdentifier("editor.card")
                }
                if let corrections {
                    CorrectionsCardSection(corrections: corrections)
                }
                if let readyLines {
                    ReadyLinesCardSection(lines: readyLines)
                }
                SummarySection(editor: editor, proposedProfile: proposedProfile, focus: detailFieldFocus)
                ExperienceSection(editor: editor, examples: readyLines?.examples, focus: rowFieldFocus)
                EducationSection(editor: editor, focus: rowFieldFocus)
                SkillsSection(editor: editor, focus: rowFieldFocus)
                LanguagesSection(editor: editor, focus: rowFieldFocus)
                CertificationsSection(editor: editor, focus: rowFieldFocus)
                ProfilesSection(editor: editor, focus: rowFieldFocus)
                InterestsSection(editor: editor, focus: rowFieldFocus)
            }
            .formStyle(.grouped)
            .readableScrollContent()
            .saveStatusTitle(title, of: editor)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("editor.menu.rename", symbol: .rename) { editor.perform(.rename) }
                            .accessibilityIdentifier("editor.menu.rename")
                        if editor.menuActions(rowsMoveInEditMode: RowEditing.movesRowsInEditMode).contains(.reorder) {
                            Button("editor.menu.reorder", symbol: .reorder) { editor.perform(.reorder) }
                                .disabled(!editor.canPerform(.reorder))
                                .accessibilityIdentifier("editor.menu.reorder")
                        }
                        if let readyLines, readyLines.isInTheMenu {
                            Button("readyLines.title", symbol: .readyPhrases) { readyLines.open() }
                                .accessibilityIdentifier("editor.menu.readyLines")
                        }
                        if let corrections, corrections.isInTheMenu {
                            Button("corrections.title", symbol: .corrections) { corrections.open() }
                                .accessibilityIdentifier("editor.menu.corrections")
                        }
                    } label: {
                        Label("editor.menu.more", symbol: .moreActions)
                    }
                    .accessibilityIdentifier("editor.more")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(action: export) {
                        Label("editor.export", symbol: .export)
                    }
                    .prominentBarButton()
                    .accessibilityIdentifier("editor.export")
                }
            }
            // Over the form, the pages of the phrases, the corrections and the profile have the Export the share hangs
            // from
            .sharePresentationFromTheLastBarButton(editor.pages.contains(where: \.hasExport) ? nil : share)
            .rowEditing(isOn: reordering)
            .haptic(.addition, trigger: editor.rowsAdded)
            .haptic(.removal, trigger: editor.rowsRemoved)
            .chipSheet(of: editor)
            // The Done bar and the keyboard take their room only after the focus lands in a new row, so a new row
            // near the bottom (a new skill goes last) would stay under them: once the room the form shows its rows in
            // shrinks, that row comes into view. The room is read from the form's scroll view, after it has taken the
            // bar and the keyboard into its insets: the view's own size changes first, and a scroll to the row from
            // there still counts the old inset and does not move. Only the bottom inset counts, and only a change of a
            // point or more (`EditorChrome.roomShrank`): the insets may wobble by a fraction of a point in rounding,
            // and a scroll to the row from there would undo the person's own. A row the person taps is the system's to
            // keep in view; a row taller than the room left would be scrolled to its top, away from the field being
            // typed in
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
            .leadsToReviewed(editor)
            // The field, or the row that adds one to a section, takes it from there once it is on screen
            .onChange(of: editor.spotToShow) { _, spot in
                switch spot?.place {
                case .form(let field): proxy.scrollTo(field)
                case .row(_, let row, _) where editor.openedEntry == nil: proxy.scrollTo(row)
                case .section(let section): proxy.scrollTo(section)
                case .row, .details, nil: break
                }
            }
            .navigationDestination(for: EditorPage.self) { page in
                switch page {
                // Rename opens it with the focus in the title field, which takes it once it is on screen (DetailsSection)
                case .details: DetailsPage(editor: editor)
                case .entry(let entry): EntryPage(editor: editor, entry: entry, examples: readyLines?.examples)
                case .readyLines:
                    if let readyLines {
                        ReadyLinesPageView(lines: readyLines, editor: editor, export: export, share: share)
                    }
                case .qualification:
                    if let readyLines {
                        QualificationPageView(lines: readyLines)
                    }
                case .corrections:
                    if let corrections {
                        CorrectionsPageView(corrections: corrections, export: export, share: share)
                    }
                case .proposedProfile:
                    if let proposedProfile {
                        ProposedProfilePageView(profile: proposedProfile, export: export, share: share)
                    }
                }
            }
        }
    }

    /// Whether the rows' edit mode is on: the menu's Reorder turns it on, and the system's Done turns it off.
    private var reordering: Binding<Bool> {
        Binding {
            editor.isReordering
        } set: { on in
            if !on { editor.stopReordering() }
        }
    }

    /// What the card shows, from the form's text now.
    private var card: NameCardContent {
        editor.nameCard
    }
}
