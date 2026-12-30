import PrestoCVPresentation
import SwiftUI

/// The page of the profile composed from the person's answers to the coach (#993): the proposed text with the ways on,
/// the text the CV has now, when it has one, and where each sentence comes from. Nothing changes until they tap. Once
/// they decided, what they decided stands in place of the card, with Undo; on a later visit, with Review, which opens
/// the card again, or a used profile beside the text it took the place of, and changes nothing. The bar says where the
/// save stands, then whether there is something to decide; on a wide screen it also keeps Export. After a decision
/// VoiceOver goes to the title, and after Undo or Review to the card.
struct ProposedProfilePageView: View {
    @Bindable var profile: ProfileProposalViewModel
    /// Opens the export of this CV.
    let export: () -> Void
    /// The share that hangs from Export while the CV's page stands beside the form (#703); nil when none is open.
    let share: PDFShare?
    @FocusState private var focus: ProposedProfileFocus?
    @AccessibilityFocusState private var spoken: ProposedProfileFocus?
    @AccessibilityFocusState private var titleIsRead: Bool
    /// Where VoiceOver goes once the keyboard is away: the field Done closed.
    @State private var afterDone = AfterDone<ProposedProfileFocus>()

    private var pageFocus: FieldFocus<ProposedProfileFocus> {
        FieldFocus(keyboard: $focus, voiceOver: $spoken)
    }

    var body: some View {
        NarrowScreenLayout { isNarrow in
            // The title and the identifier are on a stack around the form and its Done bar, as on the editor's pages
            VStack(spacing: 0) {
                form
            }
            .navigationTitle(Text("proposedProfile.title"))
            .saveStatusTitle(
                Text("proposedProfile.title"), status: profile.barLine.words, isBrief: profile.barLine.isBrief,
                mark: profile.barLine.mark, statusIdentifier: "proposedProfile.status", voiceOver: $titleIsRead
            )
            .inlineNavigationTitle()
            .toolbar {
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
            .sharePresentationFromTheLastBarButton(share)
        }
        // The editor's own reading stops while the page covers it
        .task(id: profile.occasion) { await profile.load() }
        .announce(profile.problem) { $0.words }
        .onChange(of: profile.focus) { _, now in speak(now) }
        .onChange(of: profile.standing == nil) { profile.closeIfEmpty() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("proposedProfile.page")
    }

    private func speak(_ place: ProfileFocus?) {
        switch place {
        case .proposal: spoken = .card
        case .title: titleIsRead = true
        case nil: break
        }
    }

    private var form: some View {
        Form {
            SaveStatusInForm(isBrief: profile.barLine.isBrief) {
                WholeWordsText(profile.barLine.words)
                    .footerTextStyle()
                    .accessibilityIdentifier("proposedProfile.status")
            }
            switch profile.standing {
            case .proposed(let proposal): proposed(proposal)
            case .reviewed(let review): reviewed(review)
            case .decided(let decision): Section { decided(decision) }
            case nil: EmptyView()
            }
        }
        .formStyle(.grouped)
        .readableScrollContent()
        .doneAboveTheKeyboard("editor.done", focus: DoneFields(typing: focus, in: pageFocus), afterDone: $afterDone)
    }

    @ViewBuilder
    private func proposed(_ proposal: ProfileProposal) -> some View {
        Section {} footer: {
            WholeWordsText("proposedProfile.intro")
                .font(.detail)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("proposedProfile.intro")
        }
        Section {
            if profile.editing == nil {
                card(proposal)
            } else {
                editing
            }
        }
        if let current = proposal.current {
            Section {
                WholeWordsText(verbatim: current)
                    .accessibilityIdentifier("proposedProfile.current")
            } header: {
                SectionHeader("proposedProfile.current")
            } footer: {
                if !proposal.leftOut.isEmpty {
                    WholeWordsText(ProposedProfileWords.leftOut(proposal.leftOut.count))
                        .footerTextStyle()
                        .accessibilityIdentifier("proposedProfile.leftOut")
                }
            }
        }
        Section {
            // By place: two sentences can read the same
            ForEach(proposal.sentences.indices, id: \.self) { index in
                let sentence = proposal.sentences[index]
                ListRow(sentence.text, detail: sentence.source.words, note: nil, status: nil)
            }
        } header: {
            SectionHeader("proposedProfile.sources")
        }
    }

    private func card(_ proposal: ProfileProposal) -> some View {
        let keep: LocalizedStringResource = proposal.current == nil ? "proposedProfile.notNow" : "corrections.keep"
        return ProposalCard(
            ProposalCardHead.caption(
                "proposedProfile.proposal", edit: NoticeAction("corrections.edit") { profile.startEditing() }),
            problem: profile.problem?.words,
            actions: [
                ProposalCardAction(NoticeAction("proposedProfile.use", emphasis: .preferred) {
                    Task { await profile.use(proposal) }
                }),
                ProposalCardAction(NoticeAction(keep) {
                    Task { await profile.keep() }
                }),
            ],
            voiceOver: pageFocus.voiceOver, as: ProposedProfileFocus.card
        ) {
            WholeWordsText(verbatim: proposal.text)
        }
    }

    /// A used profile beside the text it took the place of: to stay with it, or to go back.
    @ViewBuilder
    private func reviewed(_ review: ProfileReview) -> some View {
        let caption: LocalizedStringResource =
            review.isEdited ? "corrections.decided.edited" : "proposedProfile.proposal"
        let stay: LocalizedStringResource = review.isEdited ? "corrections.useEdited" : "proposedProfile.use"
        let goBack: LocalizedStringResource = review.before == nil ? "proposedProfile.notNow" : "corrections.keep"
        Section {
            ProposalCard(
                ProposalCardHead.caption(caption, edit: nil), problem: profile.problem?.words,
                actions: [
                    ProposalCardAction(NoticeAction(stay, emphasis: .preferred) { profile.stayWithUsed() }),
                    ProposalCardAction(NoticeAction(goBack) {
                        Task { await profile.goBack() }
                    }),
                ],
                voiceOver: pageFocus.voiceOver, as: ProposedProfileFocus.card
            ) {
                WholeWordsText(verbatim: review.text)
            }
        }
        if let before = review.before {
            Section {
                WholeWordsText(verbatim: before)
                    .accessibilityIdentifier("proposedProfile.before")
            } header: {
                SectionHeader("corrections.written")
            }
        }
    }

    private var editing: some View {
        ProposalCard(
            ProposalCardHead.field, problem: profile.problem?.words,
            actions: [
                ProposalCardAction(
                    NoticeAction("corrections.useEdited", emphasis: .preferred) {
                        Task {
                            await profile.useEdited()
                            if profile.editing == nil { focus = nil }
                        }
                    },
                    isOn: profile.editing?.canBeUsed == true),
                ProposalCardAction(NoticeAction("editor.cancel") {
                    focus = nil
                    profile.stopEditing()
                }),
            ],
            voiceOver: pageFocus.voiceOver, as: ProposedProfileFocus.card
        ) {
            ParagraphField(
                boxed: "proposedProfile.proposal", text: words, focus: pageFocus, as: ProposedProfileFocus.field)
        }
        .task { focus = .field }
    }

    private func decided(_ decision: ProfileDecision) -> some View {
        DecidedRow(
            decision.kind.words, place: summary, text: decision.text, isNew: decision.action == .undo, isWhole: true,
            problem: profile.problem?.words, action: action(on: decision), voiceOver: pageFocus.voiceOver,
            as: ProposedProfileFocus.card
        )
    }

    private func action(on decision: ProfileDecision) -> NoticeAction {
        switch decision.action {
        case .undo: NoticeAction("corrections.undo") { Task { await profile.undo() } }
        case .review: NoticeAction("readyLines.export.review") { profile.review() }
        }
    }

    private var summary: String { String(localized: EditorFormSection.summary.title) }

    /// What the open field holds.
    private var words: Binding<String> {
        Binding {
            profile.editing?.words ?? ""
        } set: { words in
            profile.editing?.words = words
        }
    }
}

/// What the focus of the page goes to.
enum ProposedProfileFocus: Hashable {
    /// The open field
    case field
    /// The head of the card, or what was decided: VoiceOver's focus alone
    case card
}
