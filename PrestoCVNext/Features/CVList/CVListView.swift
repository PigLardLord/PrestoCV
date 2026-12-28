import PrestoCVPresentation
import SwiftUI

/// The list column: the CVs of the store in the view model's order, under the notices of the list. While the first read
/// runs it waits; a store with no CV shows the ways to start. It reads the store when it appears, each time the app comes
/// back to the front and on a pull; the view model reads it again after its own changes. A change of a row that did not
/// work is said in a notice of its own that names the row and stays until the person hides it. An editor the person left
/// whose text is not stored has a notice under its CV's row, or above the rows when the list does not have that CV
/// (#402, decisions 16 and 17). Old CVs of the released app that the import did not bring in are said in a notice above
/// the others, which stays until the person hides it for this launch (#406).
///
/// On a phone the CV saved last is a card over the other CVs, and one CV has a page of its own; beside the editor, on an
/// iPad or a Mac, the CVs are rows. Each CV shows a small picture of its page (#694). A line under the CVs says that they
/// stay on the device. A copy and a removal the store took give a haptic.
struct CVListView: View {
    let list: CVListViewModel
    let report: LegacyImportReportViewModel
    let firstRun: FirstRunViewModel
    let selection: Binding<CVReference?>
    /// Whether a draft the store does not hold is open beside the list: an empty list then says where the CVs show, and
    /// not that there is none.
    let draftIsOpen: Bool
    /// Whether the list stays beside the CV it opens, so that its selected row shows which one is open; on a narrow
    /// screen the CV takes the list's place.
    let isBesideThePage: Bool
    /// Opens the way to start the person chose in the empty list.
    let choose: (StartChoice) -> Void
    /// The notices of the editors the shell kept, where the list shows them
    let kept: KeptNotices
    /// Writes a kept editor's text again, by its number.
    let retryKept: (Int) -> Void
    /// Opens a kept editor, by its number.
    let openKept: (Int) -> Void
    /// Opens a CV, then its export: Export PDF of the card.
    let export: (CVReference) -> Void
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // A container that stays while `content` changes, so the tasks below start when the list appears and not at
        // each change of what it shows: a read of an empty list shows the loading view for a moment, and a task that
        // started again with it read without end (#951)
        ZStack { content }
            .navigationTitle(Text("shell.sidebar.title"))
            // On the list, not on the rows: the last CV removed takes the rows away with it
            .haptic(.success, trigger: list.completedChange) { _, change in change?.kind == .duplicated }
            .haptic(.removal, trigger: list.completedChange) { _, change in change?.kind == .deleted }
            .task { await list.watchLooks() }
            // When the list appears and each time the app comes back: the time since each save moves on
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                list.refreshNow()
                await list.load()
            }
    }

    @ViewBuilder
    private var content: some View {
        switch list.content {
        case .loading:
            LoadingView("shell.sidebar.loading")
                .accessibilityIdentifier("shell.sidebar.loading")
        case .empty:
            empty
        case .rows:
            rows
        }
    }

    private var rows: some View {
        List(selection: selection) {
            notices
            keptAbove
            switch list.arrangement(on: .current) {
            case .empty:
                EmptyView()
            case .rows:
                Section {
                    // Two lists of rows, not one with a condition: a row made again takes the ground of its form
                    if isBesideThePage {
                        cvs(list.rows, as: .row, besideTheirPage: true)
                    } else {
                        cvs(list.rows, as: .row)
                    }
                } footer: {
                    footnote
                }
            case .oneCV:
                Section {
                    cvs(list.rows, as: .onlyCV)
                }
                Section {
                    duplicateAndAdapt
                } footer: {
                    footnote
                }
            case .cardAndOthers:
                Section {
                    cvs(list.latest.map { [$0] } ?? [], as: .card)
                } header: {
                    SectionHeader("list.latest.header")
                }
                Section {
                    cvs(list.others, as: .row)
                } header: {
                    SectionHeader("list.others.header")
                } footer: {
                    footnote
                }
            }
        }
        .refreshable { await list.load() }
        .accessibilityIdentifier("shell.sidebar.list")
    }

    /// The CVs in one form, each tagged with its reference for the selection, with the notice of its kept editor under
    /// it. `besideTheirPage` says the list stays beside the CV it opens, so that the selected row shows it.
    private func cvs(_ rows: [CVRow], as form: CVRowForm, besideTheirPage: Bool = false) -> some View {
        ForEach(rows) { row in
            let cv = CVRowView(
                list: list, row: row, incomplete: report.isIncomplete(row.reference), form: form,
                open: { selection.wrappedValue = row.reference }, export: { export(row.reference) }
            )
                .tag(row.reference)
            if besideTheirPage {
                cv.selectionWash(selection.wrappedValue == row.reference)
            } else {
                cv
            }
            if let notice = kept.under[row.reference] {
                keptNotice(notice)
            }
        }
    }

    /// Under the one CV: a copy of it to change for another job ad, which opens once the store holds it.
    @ViewBuilder
    private var duplicateAndAdapt: some View {
        if let row = list.rows.first {
            ChoiceRow(
                "list.action.duplicateAndAdapt", detail: "list.action.duplicateAndAdapt.detail", symbol: .duplicate,
                colour: .azure
            ) {
                let title = String(localized: "list.copy.title \(row.label)")
                Task {
                    guard let copy = await list.duplicate(row.reference, title: title) else { return }
                    selection.wrappedValue = copy
                }
            }
            .accessibilityIdentifier("list.duplicateAndAdapt")
        }
    }

    /// The line that says the CVs stay on this device, with the device's own word.
    private var footnote: some View {
        LockedFootnote("list.footer.private \(deviceWord)")
    }

    private var deviceWord: String {
        switch ListDevice.current {
        case .phone: String(localized: "list.footer.device.iphone")
        case .pad: String(localized: "list.footer.device.ipad")
        case .mac: String(localized: "list.footer.device.mac")
        }
    }

    /// A store that was used and holds no CV: a short line and the ways to start, not the welcome of a first run.
    private var empty: some View {
        ScrollView {
            VStack(spacing: Spacing.medium) {
                notices
                keptAbove
                if !draftIsOpen {
                    ScreenTitle("shell.empty.title")
                }
                WholeWordsText("shell.empty.message")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if !draftIsOpen {
                    StartChoicesView(firstRun: firstRun, choose: choose)
                }
                footnote
            }
            .screenColumn(.standalone)
        }
        .refreshable { await list.load() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shell.sidebar.empty")
    }

    // MARK: Notices

    /// The notices above the rows, each a card in a section of its own. A notice that the person can hide has the button
    /// that hides it at its corner; the tone of each is the view model's.
    @ViewBuilder
    private var notices: some View {
        legacyNotice
        ForEach(list.notices, id: \.self) { notice in
            Section {
                switch notice {
                case .stale:
                    InlineNotice(actionTitle: "list.retry", emphasis: .preferred, tone: notice.tone.look, action: reload) {
                        WholeWordsText("list.stale")
                    }
                case .failed:
                    InlineNotice(actionTitle: "list.retry", emphasis: .preferred, tone: notice.tone.look, action: reload) {
                        WholeWordsText("list.failed")
                    }
                case .unreadable(let unreadable):
                    InlineNotice(
                        tone: notice.tone.look, dismissal: NoticeAction("list.hide") { list.dismissNotice() }, actions: []
                    ) { unreadableMessage(unreadable) }
                        .accessibilityIdentifier("list.notice")
                case .rowFailure(let failure):
                    InlineNotice(
                        tone: notice.tone.look,
                        dismissal: NoticeAction(
                            "list.hide", actionIdentifier: "list.rowFailure.hide",
                            label: "list.rowFailure.hide \(failure.label)"
                        ) { list.dismissRowFailure(failure) },
                        actions: []
                    ) { rowFailureMessage(failure) }
                        .accessibilityIdentifier("list.rowFailure")
                }
            }
        }
    }

    /// The old CVs not imported, or an import that did not run: never an empty list as if the CVs were gone.
    @ViewBuilder
    private var legacyNotice: some View {
        if let notice = report.notice {
            Section {
                InlineNotice(
                    tone: notice.tone.look,
                    dismissal: NoticeAction("list.hide", actionIdentifier: "legacyImport.notice.hide") { report.hideNotice() },
                    actions: []
                ) {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        switch notice {
                        case .notImported: LegacyNotImportedLines(report: report)
                        case .didNotRun: WholeWordsText("legacyImport.failed.unknown").font(.lead)
                        }
                        kindLine("legacyImport.notice")
                    }
                }
                .accessibilityIdentifier("legacyImport.notice")
            }
        }
    }

    private var keptAbove: some View {
        ForEach(kept.above) { notice in
            Section {
                keptNotice(notice)
            }
        }
    }

    private func keptNotice(_ notice: KeptNotice) -> some View {
        KeptNoticeView(notice: notice, retry: retryKept, open: openKept)
    }

    /// The name of the CV as the person wrote it, then what did not work.
    private func rowFailureMessage(_ failure: RowFailure) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(verbatim: failure.label)
                .font(.lead)
            switch failure.status {
            case .conflict: WholeWordsText("list.status.conflict")
            case .gone: WholeWordsText("list.status.gone")
            case .tooLarge: WholeWordsText("list.status.tooLarge")
            case .failed: WholeWordsText("list.status.failed")
            }
        }
    }

    /// How many CVs could not be opened and a line for each kind of file; never where the files are.
    private func unreadableMessage(_ notice: StoreNotice) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            WholeWordsText("list.notice \(notice.count)")
                .font(.lead)
                .accessibilityIdentifier("list.notice.count")
            ForEach(notice.distinctKinds, id: \.self) { kind in
                switch kind {
                case .corrupt: kindLine("list.notice.corrupt")
                case .upgradeRequired: kindLine("list.notice.upgradeRequired")
                case .unreadable: kindLine("list.notice.unreadable")
                case .tooLarge: kindLine("list.notice.tooLarge")
                case .quarantineFailed: kindLine("list.notice.quarantineFailed")
                }
            }
        }
    }

    private func kindLine(_ key: LocalizedStringResource) -> some View {
        WholeWordsText(key)
            .font(.detail)
            .foregroundStyle(.secondary)
    }

    private func reload() {
        Task { await list.load() }
    }
}
