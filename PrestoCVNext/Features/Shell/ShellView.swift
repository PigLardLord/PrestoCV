import PrestoCVPresentation
import SwiftUI

/// The frame of the app: the list of CVs in the first column and the open CV in the detail. On a compact screen it
/// shows one column at a time, the list first. A first run shows the welcome in its place until a draft or the import
/// is open. The models decide what is open, which column shows, whether the welcome shows and whether the open CV may
/// be left; this view binds to them. It shows the export of the open CV in a sheet while the shell holds one. It tells
/// the shell when the scene stops being active, which stores the open CV at once on its way to the background. Over the
/// list it shows what the import of the released app's CVs left out, while the report's model presents it. The gear in
/// the sidebar's bar opens Settings in a sheet. The coach's chat covers all of it while the shell holds one.
struct ShellView: View {
    @Bindable var shell: ShellNavigationModel
    let list: CVListViewModel
    let firstRun: FirstRunViewModel
    let report: LegacyImportReportViewModel
    let settings: SettingsViewModel
    let licences: LicencesViewModel
    let diagnostics: DiagnosticsViewModel
    let tips: TipJarViewModel
    let support: SupportViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        screen
            .task { await firstRun.load() }
            .task { await report.load() }
            .onChange(of: scenePhase) { _, phase in shell.sceneChanged(isActive: phase == .active) }
            // At the launch and each time the app comes back: another window may have finished the questions
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await shell.readReminder()
            }
            // Here and not in the notice, which has gone by the time the answers are deleted
            .announce(shell.reminder.outcome) { $0.words }
            .fullScreenPresentation(item: coachChat) { chat in
                CoachChatView(chat: chat, close: { shell.closeCoach() })
                    .onChange(of: chat.status) { shell.coachStatusChanged() }
            }
    }

    /// The coach's chat while the shell holds one, over the welcome or the list. Closing it loses no answer.
    private var coachChat: Binding<CoachChatViewModel?> {
        Binding(
            get: { shell.coach },
            set: { chat in
                if chat == nil { shell.closeCoach() }
            }
        )
    }

    /// The notice of the coach's questions left halfway, over the list and among the ways to start.
    private var coachReminder: CoachReminderView? {
        shell.reminder.shown.map { reminder in
            CoachReminderView(
                reminder: reminder, open: { shell.showCoach() },
                delete: { Task { await shell.deleteCoachAnswers() } }, hide: { shell.reminder.hide() })
        }
    }

    @ViewBuilder
    private var screen: some View {
        switch shell.screen(for: firstRun.state) {
        case .loading:
            LoadingView("root.loading")
        case .welcome:
            FirstRunView(firstRun: firstRun, coachReminder: coachReminder, choose: start)
        case .split:
            split
        }
    }

    private var split: some View {
        NavigationSplitView(preferredCompactColumn: column) {
            CVListView(
                list: list, report: report, firstRun: firstRun, selection: selection,
                draftIsOpen: shell.showsAnUnstoredDraft, isBesideThePage: horizontalSizeClass != .compact,
                choose: start,
                coachReminder: coachReminder,
                kept: list.keptNotices(shell.keptEditors),
                retryKept: { id in Task { await shell.retryKept(id) } },
                openKept: { id in _ = shell.openKept(id) },
                export: { reference in _ = shell.openThenExport(reference) }
            )
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        // Grey: "+" is the only control of the list in the accent (#694)
                        Button { shell.showsSettings = true } label: { Label("settings.open", symbol: .settings) }
                            .tint(Color.secondary)
                            .accessibilityIdentifier("settings.open")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button { shell.showsNewCV = true } label: { Label("shell.add", symbol: .add) }
                            .tint(.startSymbol)
                            .accessibilityIdentifier("shell.add")
                    }
                }
        } detail: {
            // A destination pushes only inside a stack: in a detail column without one, it replaces the column
            NavigationStack(path: pages) {
                detail
            }
        }
        .onChange(of: list.rows) { _, rows in shell.reconcile(with: rows) }
        .navigationSplitViewStyle(.balanced)
        .modifier(LivePreviewBesideTheForm(shell: shell))
        .sheet(isPresented: $shell.showsNewCV, onDismiss: startChosenInSheet) {
            NewCVSheet(firstRun: firstRun) { choice in shell.choose(choice) }
        }
        .sheet(isPresented: $shell.showsSettings) {
            SettingsView(
                settings: settings, licences: licences, diagnostics: diagnostics, tips: tips, support: support
            )
        }
        .sheet(item: exportSheet) { sheet in
            ExportSheetView(sheet: sheet, close: { shell.closeExport() }, review: { shell.review($0) })
        }
        .sheet(isPresented: reportShown) {
            LegacyImportReportView(report: report)
        }
        // Here and not in the sheet, which has closed by the time the old copies are all removed
        .announce(report.state) { LegacyImportReportView.announcement(of: $0) }
    }

    /// The import report while its model presents it. A swipe down closes it as Not now does; it never removes the old
    /// copies.
    private var reportShown: Binding<Bool> {
        Binding(
            get: { report.isPresented },
            set: { shown in
                if !shown { report.close() }
            }
        )
    }

    /// The pages over the open CV's form, read from its editor. The path, not a destination shown by a flag: on an
    /// iPhone, Back from a page shown by a flag pushed the form a second time, and the list took two more taps (#696).
    private var pages: Binding<[EditorPage]> {
        Binding(
            get: { shell.editor?.pages ?? [] },
            set: { pages in shell.editor?.pagesChanged(to: pages) }
        )
    }

    /// The export sheet of the open CV. A swipe down closes it as Close does, which stops an export that runs.
    private var exportSheet: Binding<ExportSheetViewModel?> {
        Binding(
            get: { shell.exportSheet },
            set: { sheet in
                if sheet == nil { shell.closeExport() }
            }
        )
    }

    /// The review's sheet while it is open. A swipe down closes it as Done does; it closes too when the review goes, with
    /// the editor.
    private var reviewSheet: Binding<ImportReviewViewModel?> {
        Binding(
            get: { shell.reviewSheet },
            set: { review in
                if review == nil { shell.review?.closeSheet() }
            }
        )
    }

    /// The open CV's editor, a new one for each CV opened, at the root of the detail's stack, so the page of a row
    /// opens on top of it. While its text cannot be stored, Back is hidden (which also stops the swipe), so the person
    /// answers the status first: the notice above the form offers the ways out, and "Discard" closes the editor without
    /// storing its text. The draft of an import shows its review, and the review's sheet opens over the editor, not
    /// over the split, where the export sheet is. A PDF opened in the app while the text cannot be stored asks the
    /// shell's question over the editor (`OpenedFileDialog`). In its place, the import while the shell holds one; the
    /// shell hears of each change of its status, and opens the draft of an import that is ready.
    @ViewBuilder
    private var detail: some View {
        if let editor = shell.editor {
            EditorView(
                editor: editor, title: Text(verbatim: barTitle(of: editor)),
                pageLook: shell.selectedRow(in: list.rows)?.pageLook,
                readyLines: shell.readyLines, corrections: shell.corrections,
                proposedProfile: shell.proposedProfile, review: shell.review,
                export: { shell.openExport() }, share: shell.preview?.sheet.openShare,
                discard: { shell.discardEditor() }
            )
                .id(ObjectIdentifier(editor))
                .navigationBarBackButtonHidden(!shell.canLeave)
                .modifier(ReviewSheet(shell: shell, review: reviewSheet))
                .modifier(OpenedFileDialog(shell: shell))
        } else if let importer = shell.importer {
            ImportView(importer: importer)
                .id(ObjectIdentifier(importer))
                .onChange(of: importer.status) { shell.importStatusChanged() }
        } else {
            DetailPlaceholderView()
        }
    }

    private func barTitle(of editor: EditorViewModel) -> String {
        list.barTitle(of: shell.detail, selected: shell.selection, editorTitle: editor.content.title)
    }

    /// Goes where a way to start leads: the draft it gives, or the import.
    private func start(_ choice: StartChoice) {
        shell.start(at: firstRun.start(choice))
    }

    private func startChosenInSheet() {
        if let choice = shell.sheetDismissed() { start(choice) }
    }

    /// The system selects a row, and clears the selection when the person goes back. The model may keep the open CV (its
    /// text cannot be stored yet); the selection then stays on it.
    private var selection: Binding<CVReference?> {
        Binding(
            get: { shell.selection },
            set: { reference in
                if let reference { shell.open(.stored(reference)) } else { shell.deselect() }
            }
        )
    }

    /// Going back to the list closes the open CV, when one column shows at a time (a compact width). The system also
    /// writes the sidebar while it changes between one column and two, which is not the person going back.
    private var column: Binding<NavigationSplitViewColumn> {
        Binding(
            get: { shell.preferredColumn == .detail ? .detail : .sidebar },
            set: { column in
                shell.columnChanged(to: column == .sidebar ? .sidebar : .detail, isCollapsed: horizontalSizeClass == .compact)
            }
        )
    }
}
