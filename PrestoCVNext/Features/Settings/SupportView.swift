import PrestoCVPresentation
import SwiftUI

/// The Contact support screen (#621): what the support file holds and what it never holds, the ways to write with the
/// file attached or without it (or, with no account in Mail, to copy the address and share the file), the file as it
/// would be sent, and the emptying of the record it is made from. The file shows as written, monospaced and selectable,
/// so the person reads what support would read. It reads the file each time it opens; the model says what to offer, the
/// view words it (R5).
struct SupportView: View {
    let support: SupportViewModel
    /// Whether the file shows under its row; it opens on a tap, so the screen starts short
    @State private var showsFile = false
    /// Whether the focus of VoiceOver is on the line that says the record is empty: after a Clear, the button it was on is gone
    @AccessibilityFocusState private var emptyHasFocus: Bool
    /// Where the focus of VoiceOver is among the notice and the row that writes: after a composer closes, the model says
    /// where it goes
    @AccessibilityFocusState private var focused: SupportFocusTarget?

    var body: some View {
        content
            .navigationTitle(Text("settings.support.contact"))
            .inlineNavigationTitle()
            .task { await support.load() }
            .onDisappear { support.screenDeparted() }
            .announce(support.cleared, words: { _ in "support.empty" })
            .announce(support.clearFailures, words: { _ in "support.clear.failed" })
            .announce(support.announcement, words: { $0.words })
            .announce(support.copyConfirmation, words: { _ in "support.copied" })
            .onChange(of: support.cleared) { emptyHasFocus = true }
            .onChange(of: support.focus) { focused = support.focus?.target }
    }

    @ViewBuilder
    private var content: some View {
        switch support.state {
        case .loading:
            LoadingView("support.loading")
                .accessibilityIdentifier("support.loading")
        case .shown:
            shown
        }
    }

    private var shown: some View {
        Form {
            Section {
                WholeWordsText("support.explain")
                    .accessibilityIdentifier("support.explain")
            } footer: {
                Text("support.kept")
            }
            Section {
                writing
            }
            Section {
                DisclosureGroup(isExpanded: $showsFile) {
                    Text(english(support.file))
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                        .accessibilityIdentifier("support.file")
                } label: {
                    // On the label, not the group: the group's identifier would also name the file under it
                    Text("support.preview")
                        .frame(minHeight: TapTarget.minimumHeight)
                        .accessibilityIdentifier("support.preview")
                }
            }
            Section {
                record
            }
        }
        .formStyle(.grouped)
    }

    /// What the last mail or share left to tell; then, with an account in Mail, writing with the file attached, else that
    /// there is none, with the address to copy and the file to share; then writing without the file.
    @ViewBuilder
    private var writing: some View {
        if let notice = support.notice {
            InlineNotice(actions: []) {
                WholeWordsText(notice.words)
            }
            .accessibilityFocused($focused, equals: .notice)
            .accessibilityIdentifier("support.notice")
        }
        if support.offersMailWithFile {
            Button {
                Task { await support.writeWithFile() }
            } label: {
                Text("support.with")
                    .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityHint(Text("support.with.hint"))
            .accessibilityFocused($focused, equals: .writing)
            .accessibilityIdentifier("support.with")
            .mailPresentation(support.mail)
        }
        if support.offersAddressAndShare {
            WholeWordsText("support.noMail")
                .accessibilityIdentifier("support.noMail")
            Button {
                copyToPasteboard(support.addressToCopy())
            } label: {
                Group {
                    if support.didCopyAddress {
                        Label("support.copied", systemImage: "checkmark")
                    } else {
                        Label("support.copyAddress", systemImage: "doc.on.doc")
                    }
                }
                .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("support.copyAddress")
            Button {
                Task { await support.shareFile() }
            } label: {
                Label("support.share", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("support.share")
            .sharePresentation(support.share)
        }
        if let mail = support.mailWithoutFile {
            LinkRow("support.without", hint: "support.without.hint", destination: mail)
                .accessibilityIdentifier("support.without")
        }
    }

    /// The file's text in the language it is written in, for VoiceOver: English for support, inside a localised screen.
    private func english(_ text: String) -> AttributedString {
        var spoken = AttributedString(text)
        spoken.languageIdentifier = support.fileLanguage
        return spoken
    }

    /// When the last Clear failed, that, before the button; then Clear while the record holds something to empty, else that it
    /// is empty.
    @ViewBuilder
    private var record: some View {
        if support.clearFailed {
            Text("support.clear.failed")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("support.clear.failed")
        }
        if support.offersClear {
            Button(role: .destructive) {
                Task { await support.clear() }
            } label: {
                Text("support.clear")
                    .frame(minHeight: TapTarget.minimumHeight)
            }
            .accessibilityIdentifier("support.clear")
        } else {
            Text("support.empty")
                .frame(minHeight: TapTarget.minimumHeight)
                .accessibilityFocused($emptyHasFocus)
                .accessibilityIdentifier("support.empty")
        }
    }
}

extension SupportNotice {
    /// What the screen tells: the mail is in the outbox of Mail, it could not be prepared, or the file could not be shared.
    var words: LocalizedStringResource {
        switch kind {
        case .mailSent: "support.mail.sent"
        case .mailFailed: "support.mail.failed"
        case .shareFailed: "support.share.failed"
        }
    }
}
