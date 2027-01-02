import PrestoCVPresentation
import SwiftUI

/// The page of the phrases for the person's trade (#720): the person ticks what is true of them, and it goes in the CV
/// at once. The phrases stand by the section of the CV they go in, a few first and then all; those written for the bank
/// come before those of the public databases, which say where they come from. A phrase with a gap opens its field, and
/// goes in the CV once the field is filled. With more than one job a menu says which one takes the duties; with none,
/// the page asks for one. Where the law asks for a qualification, the page asks that question alone. Undo, in the bar,
/// takes back the last change. Once a qualification is answered, here or in the coach, the answer stands at the top
/// with the button that asks again. The bar says where the save stands, then how many phrases are in the CV; on a wide
/// screen, where the page stands beside the CV's page, it also keeps Export.
///
/// The button that puts a phrase in the CV goes away once it did, and so does Undo: VoiceOver goes to the phrase then,
/// or after Undo to the title when the phrase is not on the screen.
struct ReadyLinesPageView: View {
    let lines: ReadyLinesViewModel
    let editor: EditorViewModel
    /// Opens the export of this CV.
    let export: () -> Void
    /// The share that hangs from Export while the CV's page stands beside the form (#703); nil when none is open.
    let share: PDFShare?
    @FocusState private var focus: ReadyLinesFocus?
    @AccessibilityFocusState private var spoken: ReadyLinesFocus?
    @AccessibilityFocusState private var titleIsRead: Bool
    /// Where VoiceOver goes once the keyboard is away: the field Done closed, or the phrase just put in the CV.
    @State private var afterDone = AfterDone<ReadyLinesFocus>()
    @State private var onScreen = PhrasesOnScreen()

    private var pageFocus: FieldFocus<ReadyLinesFocus> {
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
                mark: lines.barLine.mark, statusIdentifier: "readyLines.status", voiceOver: $titleIsRead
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
                Button("readyLines.undo", symbol: .undo, action: undo)
                .accessibilityIdentifier("readyLines.undo")
            }
        }
        if !isNarrow {
            ToolbarItem(placement: .primaryAction) {
                Button(action: export) {
                    Label("editor.export", symbol: .export)
                }
                .prominentBarButton()
                .accessibilityIdentifier("editor.export")
            }
        }
    }

    private func undo() {
        Task {
            let changed = await lines.undo()
            switch lines.spot(afterUndoing: changed, onScreen: onScreen.lines) {
            case .line(let line): spoken = .line(line)
            case .title: titleIsRead = true
            }
        }
    }

    /// Puts the phrase in the CV and VoiceOver on it. With the keyboard up, VoiceOver goes once the keyboard is away,
    /// as after Done: before, the system would move it again.
    private func putIn(_ line: ReadyLineID) {
        let isTyping = focus != nil
        if isTyping {
            afterDone.done(leaving: .line(line))
            focus = nil
        }
        Task {
            await lines.putIn(line)
            if !isTyping { spoken = .line(line) }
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
            if !lines.answers.isEmpty {
                Section {
                    ForEach(lines.answers) { answer in
                        AnswerRow(
                            answer.words, question: answer.questionWords, warnings: answer.warnings,
                            action: NoticeAction(
                                "readyLines.answer.change", actionIdentifier: "readyLines.answer.change",
                                label: "readyLines.answer.change.label"
                            ) { lines.reopen(answer) }
                        )
                    }
                }
            }
            if !lines.sections.isEmpty || !lines.answers.isEmpty {
                Section {} footer: {
                    ReadyLinesIntro(lines: lines)
                }
            }
            ForEach(lines.sections) { section in
                ReadyLinesSectionView(
                    lines: lines, section: section, focus: pageFocus, onScreen: onScreen, putIn: putIn,
                    isLast: section.id == lines.sections.last?.id
                )
            }
        }
        .formStyle(.grouped)
        .readableScrollContent()
        .doneAboveTheKeyboard("editor.done", focus: DoneFields(typing: focus, in: pageFocus), afterDone: $afterDone)
    }
}

/// What the focus of the page goes to.
enum ReadyLinesFocus: Hashable {
    /// The field of a gap: its line and its token
    case field(line: ReadyLineID, token: String)
    /// The phrase itself: VoiceOver's focus alone
    case line(ReadyLineID)
}

/// The phrases whose rows the form holds on the screen now. No view is drawn again when they change: they are read when
/// a change is undone.
@MainActor
private final class PhrasesOnScreen {
    var lines: Set<ReadyLineID> = []
}

/// The question on a qualification the person answered, asked again alone over the page of the phrases (#720), with the
/// answer they gave marked. An answer goes back to the phrases; so does Back, which changes nothing.
struct QualificationPageView: View {
    let lines: ReadyLinesViewModel

    var body: some View {
        Form {
            if let answer = lines.reopened {
                QualificationSection(
                    lines: lines, qualification: answer.id, question: answer.question, given: answer.holds,
                    saysWhy: answer.isRequired)
            }
        }
        .formStyle(.grouped)
        .readableScrollContent()
        .navigationTitle(Text("readyLines.title"))
        .inlineNavigationTitle()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readyLines.qualification")
    }
}

/// The question on a qualification, with its two answers.
private struct QualificationSection: View {
    let lines: ReadyLinesViewModel
    let qualification: String
    /// The coach's own question on it, as the catalogue's key
    let question: String
    /// The answer given before; nil while there is none
    var given: Bool?
    /// Whether it says that the law asks for it in this trade
    var saysWhy = true
    @Environment(\.locale) private var locale

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: Spacing.small) {
                WholeWordsText(LocalizedStringResource(String.LocalizationValue(question)))
                    .font(.lead)
                if saysWhy {
                    WholeWordsText("readyLines.qualification.why")
                        .font(.detail)
                        .foregroundStyle(.secondary)
                }
                FlowLayout {
                    QuickPick(verbatim: CoachReply.yes.shown(in: locale), isChosen: given == true, ground: .row) {
                        answer(holds: true)
                    }
                        .accessibilityIdentifier("readyLines.qualification.yes")
                    QuickPick(verbatim: CoachReply.no.shown(in: locale), isChosen: given == false, ground: .row) {
                        answer(holds: false)
                    }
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
            if case .lines(let heading) = lines.status, heading.isCloseTrade {
                WholeWordsText("readyLines.closeTrade \(heading.trade)")
                    .accessibilityIdentifier("readyLines.closeTrade")
            }
            if lines.hasNoLines {
                WholeWordsText("readyLines.empty.title")
                WholeWordsText("readyLines.empty.message")
            } else {
                WholeWordsText(intro)
                    .accessibilityIdentifier("readyLines.intro")
            }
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
    let focus: FieldFocus<ReadyLinesFocus>
    let onScreen: PhrasesOnScreen
    let putIn: (ReadyLineID) -> Void
    /// The last one says where the phrases come from, under it.
    let isLast: Bool

    var body: some View {
        Section {
            if section.id == .experience {
                jobRows
            }
            rows(section.curated)
            if section.headsTheOpenLines {
                WholeWordsText("readyLines.openLines")
                    .font(.groupLabel)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
            }
            rows(section.open)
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

    private func rows(_ rows: [ReadyLineRow]) -> some View {
        ReadyLineRows(lines: lines, rows: rows, focus: focus, onScreen: onScreen, putIn: putIn)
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
    let focus: FieldFocus<ReadyLinesFocus>
    let onScreen: PhrasesOnScreen
    let putIn: (ReadyLineID) -> Void

    var body: some View {
        let chips = rows.filter(\.showsAsAChip)
        if !chips.isEmpty {
            FlowLayout {
                ForEach(chips) { row in
                    QuickPick(verbatim: row.spoken, isChosen: row.standing == .inTheCV, ground: .row) { tap(row) }
                        .accessibilityValue(Text(verbatim: row.spokenStanding(otherJob: nil)))
                        .accessibilityFocused(focus.voiceOver, equals: .line(row.id))
                        .accessibilityIdentifier("readyLines.skill")
                        .modifier(ToldOnScreen(line: row.id, onScreen: onScreen))
                }
            }
            // The line under the chips starts where the words of the row under it start, not at the first chip's words
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            if let problem = lines.problem, chips.contains(where: { $0.id == problem.line }) {
                FieldNote(problem.words)
            }
        }
        ForEach(rows.filter { !$0.showsAsAChip }) { row in
            let otherJob = lines.otherJob(of: row)
            ProposalRow(
                row.parts, mark: row.mark, notes: row.notes(otherJob: otherJob), label: row.spoken,
                value: row.spokenStanding(otherJob: otherJob), voiceOver: focus.voiceOver, as: .line(row.id),
                actionIdentifier: "readyLines.line", action: { tap(row) }
            ) {
                if row.standing == .waitsForValue {
                    ReadyLineFields(lines: lines, row: row, focus: focus) { putIn(row.id) }
                }
                if let problem = lines.problem, problem.line == row.id {
                    FieldNote(problem.words)
                }
            }
            .id(row.id)
            .modifier(ToldOnScreen(line: row.id, onScreen: onScreen))
        }
    }

    private func tap(_ row: ReadyLineRow) {
        Task { await lines.tap(row.id) }
    }
}

/// Keeps in `onScreen` whether the phrase's row is on the screen.
private struct ToldOnScreen: ViewModifier {
    let line: ReadyLineID
    let onScreen: PhrasesOnScreen

    func body(content: Content) -> some View {
        content
            .onAppear { onScreen.lines.insert(line) }
            .onDisappear { onScreen.lines.remove(line) }
    }
}

/// The fields of the values a phrase waits for, each under its question, and beside the last one the button that puts
/// the phrase in the CV, off until they are filled.
private struct ReadyLineFields: View {
    let lines: ReadyLinesViewModel
    let row: ReadyLineRow
    let focus: FieldFocus<ReadyLinesFocus>
    let putIn: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ForEach(row.fields) { field in
                LabeledField(
                    boxed: field.words, text: value(of: field), focus: focus,
                    as: ReadyLinesFocus.field(line: row.id, token: field.id)
                ) {
                    if field.id == row.fields.last?.id {
                        MiniButton("readyLines.putIn", emphasis: .preferred, action: putIn)
                            .disabled(!lines.canPutIn(row.id))
                            .accessibilityIdentifier("readyLines.putIn")
                    }
                }
                .fieldInput(field.isNumber ? .year : .plain)
            }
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
