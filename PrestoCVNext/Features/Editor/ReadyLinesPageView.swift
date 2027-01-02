import PrestoCVPresentation
import SwiftUI

/// The page of the phrases for the person's trade (#720, #1070). The skills are ticked: the person ticks what is true
/// of them, and it goes in the CV at once; those written for the bank come before those of the public databases, which
/// say where they come from. The phrases of the profile and of the jobs are examples: a tap copies one, and the CV does
/// not change. Each stands by the section of the CV it is for, a few first and then all. A phrase ticked before they
/// were examples, whose value was never written, stands at the top, where the person completes it or lets it go. Where
/// the law asks for a qualification, the page asks that question alone. Undo, in the bar, takes back the last change.
/// Once a qualification is answered, here or in the coach, the answer stands at the top with the button that asks
/// again. The bar says where the save stands, then how many are in the CV; on a wide screen, where the page stands
/// beside the CV's page, it also keeps Export.
///
/// A phrase to complete goes away once it is in the CV or let go, and Undo once it is used: VoiceOver goes to the next
/// phrase that waits, or after Undo to the line that changed, else to the title.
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
    /// Where VoiceOver goes once the keyboard is away: the field Done closed, or where it goes as a phrase to complete
    /// goes away.
    @State private var afterDone = AfterDone<ReadyLinesFocus>()
    @State private var onScreen = PhrasesOnScreen()

    private var pageFocus: FieldFocus<ReadyLinesFocus> {
        FieldFocus(keyboard: $focus, voiceOver: $spoken)
    }

    private var doneFields: ReadyLinesDoneFields {
        ReadyLinesDoneFields(typing: focus, focus: pageFocus, titleIsRead: $titleIsRead)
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
            doneFields.speak(ReadyLinesFocus(lines.spot(afterUndoing: changed, onScreen: onScreen.lines)))
        }
    }

    /// Changes the phrase to complete, which then goes away, and puts VoiceOver on what comes next; on the phrase when
    /// it did not change. With the keyboard up, VoiceOver goes once the keyboard is away, as after Done: before, the
    /// system would move it again.
    private func complete(_ line: ReadyLineID, by change: @escaping @MainActor () async -> Void) {
        let next = ReadyLinesFocus(lines.spot(afterCompleting: line))
        let isTyping = focus != nil
        if isTyping {
            afterDone.done(leaving: next)
            focus = nil
        }
        Task {
            await change()
            if !isTyping { doneFields.speak(lines.problem?.line == line ? .line(line) : next) }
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
            if saysWhoseTheyAre {
                Section {} footer: {
                    ReadyLinesIntro(lines: lines)
                }
            }
            if !lines.toComplete.isEmpty {
                Section {
                    ForEach(lines.toComplete) { row in
                        ReadyLineRowView(
                            lines: lines, row: row, focus: pageFocus, onScreen: onScreen,
                            tap: { complete(row.id) { await lines.tap(row.id) } },
                            putIn: { complete(row.id) { await lines.putIn(row.id) } })
                    }
                } header: {
                    SectionHeader("readyLines.toComplete.title")
                } footer: {
                    Text(
                        lines.toComplete.count == 1
                            ? "readyLines.toComplete.footer" : "readyLines.toComplete.footer.several")
                }
            }
            if let skills = lines.skills {
                SkillsToTick(lines: lines, skills: skills, focus: pageFocus, onScreen: onScreen)
            }
            exampleSection(.profile, in: .summary)
            exampleSection(.duties, in: .experiences)
            if !lines.hasNoLines {
                Section {} footer: {
                    ReadyLinesCredits(lines: lines)
                }
            }
        }
        .formStyle(.grouped)
        .readableScrollContent()
        .doneAboveTheKeyboard("editor.done", focus: doneFields, afterDone: $afterDone)
    }

    /// Whether the top of the page says whose phrases they are, or that there is none beside an answer.
    private var saysWhoseTheyAre: Bool {
        if lines.hasNoLines { return !lines.answers.isEmpty }
        if case .lines(let heading) = lines.status { return heading.isCloseTrade }
        return false
    }

    /// The example phrases of one section of the CV, under the header of that section in the editor; the last ones say
    /// what to do with them.
    @ViewBuilder
    private func exampleSection(
        _ place: PhraseExamplesViewModel.Place, in section: EditorFormSection
    ) -> some View {
        if lines.examples.list(in: place) != nil {
            Section {
                PhraseExampleRows(examples: lines.examples, place: place)
            } header: {
                section.header(count: nil)
            } footer: {
                if place == .duties || lines.examples.list(in: .duties) == nil {
                    Text("readyLines.examples.footer.page")
                }
            }
        }
    }
}

/// What the focus of the page goes to.
enum ReadyLinesFocus: Hashable {
    /// The field of a gap: its line and its token
    case field(line: ReadyLineID, token: String)
    /// The phrase itself: VoiceOver's focus alone
    case line(ReadyLineID)
    /// The page's title, in the bar: VoiceOver's focus alone
    case title

    init(_ spot: ReadyLinesSpot) {
        self = switch spot {
        case .line(let line): .line(line)
        case .title: .title
        }
    }
}

/// The fields of the page as Done works on them: VoiceOver may go to the title, which is in the bar and has a focus of
/// its own.
@MainActor
private struct ReadyLinesDoneFields: DoneFocus {
    let typing: ReadyLinesFocus?
    let focus: FieldFocus<ReadyLinesFocus>
    let titleIsRead: AccessibilityFocusState<Bool>.Binding

    func putKeyboardAway() {
        focus.keyboard.wrappedValue = nil
    }

    func speak(_ place: ReadyLinesFocus) {
        if place == .title {
            titleIsRead.wrappedValue = true
        } else {
            focus.voiceOver.wrappedValue = place
        }
    }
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

/// Whose phrases they are when the person said they lack the qualification of their trade, or that there is none.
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
            }
        }
        .font(.detail)
        .foregroundStyle(.secondary)
    }
}

/// Where the phrases come from.
private struct ReadyLinesCredits: View {
    let lines: ReadyLinesViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            if lines.hasCuratedLines || !lines.examples.isEmpty {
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

/// The skills to tick, under the header of the skills in the editor with how many are taken: those written for the
/// bank, those of the public databases, and the row that shows all.
private struct SkillsToTick: View {
    let lines: ReadyLinesViewModel
    let skills: ReadyLinesSection
    let focus: FieldFocus<ReadyLinesFocus>
    let onScreen: PhrasesOnScreen

    var body: some View {
        Section {
            rows(skills.curated)
            if skills.headsTheOpenLines {
                WholeWordsText("readyLines.openLines")
                    .font(.groupLabel)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
            }
            rows(skills.open)
            if skills.more > 0 {
                MoreRow("readyLines.more \(skills.more)") { lines.showAllSkills() }
                    .accessibilityIdentifier("readyLines.more.skills")
            }
        } header: {
            EditorFormSection.skills.header(taken: skills.inTheCV, of: skills.total)
                .accessibilityIdentifier("readyLines.header.skills")
        } footer: {
            Text(intro)
                .accessibilityIdentifier("readyLines.intro")
        }
    }

    private func rows(_ rows: [ReadyLineRow]) -> some View {
        ForEach(rows) { row in
            ReadyLineRowView(
                lines: lines, row: row, focus: focus, onScreen: onScreen,
                tap: { Task { await lines.tap(row.id) } })
        }
    }

    /// To tick what is true, and to read again what no one wrote for the bank.
    private var intro: LocalizedStringResource {
        if lines.hasCuratedLines { return "readyLines.intro" }
        return lines.hasMachineTranslations ? "readyLines.intro.translated" : "readyLines.intro.open"
    }
}

/// A skill to tick, or a phrase to complete with its fields under it.
private struct ReadyLineRowView: View {
    let lines: ReadyLinesViewModel
    let row: ReadyLineRow
    let focus: FieldFocus<ReadyLinesFocus>
    let onScreen: PhrasesOnScreen
    let tap: () -> Void
    /// Puts a phrase to complete in the CV; nil for a skill, which needs no value.
    var putIn: (() -> Void)?

    var body: some View {
        ProposalRow(
            row.parts, mark: row.mark, notes: row.notes, label: row.spoken, value: row.spokenStanding,
            voiceOver: focus.voiceOver, as: .line(row.id), actionIdentifier: "readyLines.line", action: tap
        ) {
            if let putIn {
                ReadyLineFields(lines: lines, row: row, focus: focus, putIn: putIn)
            }
            if let problem = lines.problem, problem.line == row.id {
                FieldNote(problem.words)
            }
        }
        .id(row.id)
        .modifier(ToldOnScreen(line: row.id, onScreen: onScreen))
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
