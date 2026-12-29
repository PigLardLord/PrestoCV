import PrestoCVPresentation
import SwiftUI

/// The page of the phrases for the person's trade (#720): the person ticks what is true of them, and it goes in the CV
/// at once. The phrases stand by the section of the CV they go in, a few first and then all; those written for the bank
/// come before those of the public databases, which say where they come from. A phrase with a gap opens its field, and
/// goes in the CV once the field is filled. With more than one job a menu says which one takes the duties; with none,
/// the page asks for one. Where the law asks for a qualification, the page asks that question alone. Undo, in the bar,
/// takes back the last change. The bar says where the save stands, then how many phrases are in the CV; on a wide
/// screen, where the page stands beside the CV's page, it also keeps the editor's menu and Export.
struct ReadyLinesPageView: View {
    let lines: ReadyLinesViewModel
    let editor: EditorViewModel
    /// Opens the export of this CV.
    let export: () -> Void
    /// The share that hangs from Export while the CV's page stands beside the form (#703); nil when none is open.
    let share: PDFShare?
    @FocusState private var focus: ReadyLineFieldName?
    @AccessibilityFocusState private var spoken: ReadyLineFieldName?
    /// The field VoiceOver goes back to once Done has put the keyboard away.
    @State private var afterDone = AfterDone<ReadyLineFieldName>()

    private var fieldFocus: FieldFocus<ReadyLineFieldName> {
        FieldFocus(keyboard: $focus, voiceOver: $spoken)
    }

    var body: some View {
        NarrowScreenLayout { isNarrow in
            // The title and the identifier are on a stack around the form and its Done bar, as on the editor's pages
            VStack(spacing: 0) {
                content
            }
            .navigationTitle(Text("readyLines.title"))
            .saveStatusTitle(
                Text("readyLines.title"), status: lines.barLine.words, isBrief: lines.barLine.isBrief,
                mark: lines.barLine.mark, statusIdentifier: "readyLines.status"
            )
            .inlineNavigationTitle()
            .toolbar { bar(isNarrow: isNarrow) }
            .sharePresentationFromTheLastBarButton(share)
        }
        .announce(lines.problem) { $0.words }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readyLines.page")
    }

    @ToolbarContentBuilder
    private func bar(isNarrow: Bool) -> some ToolbarContent {
        if lines.undoable != nil {
            ToolbarItem(placement: .primaryAction) {
                Button("readyLines.undo", symbol: .undo) {
                    Task { await lines.undo() }
                }
                .accessibilityIdentifier("readyLines.undo")
            }
        }
        if !isNarrow {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("editor.menu.rename", symbol: .rename) { editor.perform(.rename) }
                        .accessibilityIdentifier("editor.menu.rename")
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
    }

    @ViewBuilder
    private var content: some View {
        if lines.status == .loading {
            LoadingView("readyLines.loading")
        } else if lines.showsNothing {
            EmptyStateView(symbol: .readyPhrases, title: "readyLines.empty.title", message: "readyLines.empty.message")
        } else {
            ScrollViewReader { proxy in
                form
                    // The first phrase that waits, where the export's notice leads
                    .task(id: lines.lineToShow) {
                        guard let line = lines.lineToShow else { return }
                        proxy.scrollTo(line, anchor: .center)
                        lines.lineWasShown()
                    }
            }
        }
    }

    private var form: some View {
        Form {
            SaveStatusInForm(isBrief: lines.barLine.isBrief) {
                WholeWordsText(lines.barLine.words)
                    .footerTextStyle()
                    .accessibilityIdentifier("readyLines.status")
            }
            if case .asksQualification(let qualification, _) = lines.status,
               let question = lines.qualificationQuestion {
                QualificationSection(lines: lines, qualification: qualification, question: question)
            }
            if !lines.sections.isEmpty {
                Section {} footer: {
                    ReadyLinesIntro(lines: lines)
                }
            }
            ForEach(lines.sections) { section in
                ReadyLinesSectionView(
                    lines: lines, section: section, focus: fieldFocus, isLast: section.id == lines.sections.last?.id
                )
            }
        }
        .formStyle(.grouped)
        .readableScrollContent()
        .doneAboveTheKeyboard("editor.done", focus: DoneFields(typing: focus, in: fieldFocus), afterDone: $afterDone)
    }
}

/// The field of a gap: its line and its token.
struct ReadyLineFieldName: Hashable {
    let line: ReadyLineID
    let token: String
}

/// The question on a qualification the law asks for, with its two answers.
private struct QualificationSection: View {
    let lines: ReadyLinesViewModel
    let qualification: String
    /// The coach's own question on it, as the catalogue's key
    let question: String

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Spacing.small) {
                WholeWordsText(LocalizedStringResource(String.LocalizationValue(question)))
                    .font(.lead)
                WholeWordsText("readyLines.qualification.why")
                    .font(.detail)
                    .foregroundStyle(.secondary)
                FlowLayout {
                    QuickPick(verbatim: CoachReply.yes.shown, ground: .row) { answer(holds: true) }
                        .accessibilityIdentifier("readyLines.qualification.yes")
                    QuickPick(verbatim: CoachReply.no.shown, ground: .row) { answer(holds: false) }
                        .accessibilityIdentifier("readyLines.qualification.no")
                }
            }
            .padding(.vertical, Spacing.small)
        }
    }

    private func answer(holds: Bool) {
        Task { await lines.answer(qualification, holds: holds) }
    }
}

/// What to do with the phrases, and whose they are when the person said they lack the qualification of their trade.
private struct ReadyLinesIntro: View {
    let lines: ReadyLinesViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            if case .lines(let heading) = lines.status, heading.missing != nil {
                WholeWordsText("readyLines.closeTrade \(heading.trade)")
                    .accessibilityIdentifier("readyLines.closeTrade")
            }
            WholeWordsText(intro)
                .accessibilityIdentifier("readyLines.intro")
        }
        .font(.detail)
        .foregroundStyle(.secondary)
    }

    /// To tick what is true, and to read again what no one wrote for the bank.
    private var intro: LocalizedStringResource {
        if lines.hasCuratedLines { return "readyLines.intro" }
        return lines.hasMachineTranslations ? "readyLines.intro.translated" : "readyLines.intro.open"
    }
}

/// Where the phrases come from.
private struct ReadyLinesCredits: View {
    let lines: ReadyLinesViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            if lines.hasCuratedLines {
                WholeWordsText("readyLines.credits.own")
            }
            if let credits {
                WholeWordsText(credits)
            }
        }
        .footerTextStyle()
        .accessibilityIdentifier("readyLines.credits")
    }

    /// The credits of the public databases, one after the other; nil when no line comes from them.
    private var credits: LocalizedStringResource? {
        let names = lines.credits.map { String(localized: $0.credit) }
        guard let first = names.first else { return nil }
        let all = names.dropFirst().reduce(first) { String(localized: "readyLines.credits.next \($0) \($1)") }
        return "readyLines.credits \(all)"
    }
}

/// The phrases that go in one section of the CV, under the header of that section in the editor with how many are
/// taken: the job they go in, those written for the bank, those of the public databases, and the row that shows all.
private struct ReadyLinesSectionView: View {
    let lines: ReadyLinesViewModel
    let section: ReadyLinesSection
    let focus: FieldFocus<ReadyLineFieldName>
    /// The last one says where the phrases come from, under it.
    let isLast: Bool

    var body: some View {
        Section {
            if section.id == .experience {
                jobRows
            }
            ReadyLineRows(lines: lines, rows: section.curated, focus: focus)
            if section.headsTheOpenLines {
                WholeWordsText("readyLines.openLines")
                    .font(.groupLabel)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
            }
            ReadyLineRows(lines: lines, rows: section.open, focus: focus)
            if section.more > 0 {
                MoreRow("readyLines.more \(section.more)") { lines.showAll(section.id) }
                    .accessibilityIdentifier("readyLines.more.\(section.id)")
            }
        } header: {
            section.id.formSection.header(taken: section.inTheCV, of: section.total)
                .accessibilityIdentifier("readyLines.header.\(section.id)")
        } footer: {
            if isLast {
                ReadyLinesCredits(lines: lines)
            }
        }
    }

    @ViewBuilder
    private var jobRows: some View {
        if lines.needsAJob {
            WholeWordsText("readyLines.needsAJob")
                .foregroundStyle(.secondary)
            ActionRow("readyLines.addJob", sign: .add) { lines.addJob() }
                .accessibilityIdentifier("readyLines.addJob")
        } else if lines.asksForTheJob {
            ValueMenu("readyLines.job", selection: job, form: .quietValue) {
                ForEach(lines.jobs) { job in
                    Text(verbatim: job.words).tag(Optional(job.id))
                }
            }
            .accessibilityIdentifier("readyLines.job")
        }
    }

    /// The job the duties go in.
    private var job: Binding<RowID?> {
        Binding {
            lines.job
        } set: { row in
            if let row { Task { await lines.pickJob(row) } }
        }
    }
}

/// Some phrases of a section: skills as chips, together in one row, and any other phrase in a row of its own, as a
/// skill with a gap, which needs its field.
private struct ReadyLineRows: View {
    let lines: ReadyLinesViewModel
    let rows: [ReadyLineRow]
    let focus: FieldFocus<ReadyLineFieldName>

    var body: some View {
        let chips = rows.filter(\.showsAsAChip)
        if !chips.isEmpty {
            FlowLayout {
                ForEach(chips) { row in
                    QuickPick(verbatim: row.spoken, isChosen: row.standing == .inTheCV, ground: .row) { tap(row) }
                        .accessibilityValue(Text(verbatim: row.spokenStanding))
                        .accessibilityIdentifier("readyLines.skill")
                }
            }
            if let problem = lines.problem, chips.contains(where: { $0.id == problem.line }) {
                FieldNote(problem.words)
            }
        }
        ForEach(rows.filter { !$0.showsAsAChip }) { row in
            ProposalRow(
                row.parts, mark: row.mark, note: row.sourceWords, label: row.spoken, value: row.spokenStanding,
                actionIdentifier: "readyLines.line", action: { tap(row) }
            ) {
                if row.standing == .waitsForValue {
                    ReadyLineFields(lines: lines, row: row, focus: focus)
                }
                if let problem = lines.problem, problem.line == row.id {
                    FieldNote(problem.words)
                }
            }
            .id(row.id)
        }
    }

    private func tap(_ row: ReadyLineRow) {
        Task { await lines.tap(row.id) }
    }
}

/// The fields of the values a phrase waits for, each under its question, and the button that puts the phrase in the CV,
/// off until they are filled.
private struct ReadyLineFields: View {
    let lines: ReadyLinesViewModel
    let row: ReadyLineRow
    let focus: FieldFocus<ReadyLineFieldName>

    var body: some View {
        SideBySide(.fieldAndButton) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ForEach(row.fields) { field in
                    LabeledField(
                        boxed: field.words, text: value(of: field), focus: focus,
                        as: ReadyLineFieldName(line: row.id, token: field.id)
                    )
                    .fieldInput(field.isNumber ? .year : .plain)
                    .accessibilityIdentifier("readyLines.field")
                }
            }
            MiniButton("readyLines.putIn", emphasis: .preferred) {
                focus.keyboard.wrappedValue = nil
                Task { await lines.putIn(row.id) }
            }
            .disabled(!lines.canPutIn(row.id))
            .accessibilityIdentifier("readyLines.putIn")
        }
    }

    private func value(of field: ReadyLineField) -> Binding<String> {
        Binding {
            lines.typed(field.id, of: row.id)
        } set: { value in
            lines.type(value, in: field.id, of: row.id)
        }
    }
}
