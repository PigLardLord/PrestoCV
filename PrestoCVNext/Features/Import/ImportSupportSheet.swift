import PrestoCVPresentation
import SwiftUI

/// The sheet Contact Support opens from the alert of a failed import (#680): what goes with the mail, one switch that
/// attaches the CV, off, offered only when the app kept one, and the way to write: the mail with the support file, or,
/// with no account in Mail, the address to copy and the file to share. The model decides what to offer (R5); the rows
/// are those of the design system, as in Contact support. The switch stays the system's until #700 rebuilds the
/// import: a `SwitchRow` in a form row is 22 points taller than this one.
struct ImportSupportSheet: View {
    let request: ImportSupportViewModel
    /// What Cancel does: the sheet closes and the CV is dropped.
    let cancel: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("import.support.line")
                        .accessibilityIdentifier("import.support.line")
                }
                if let kind = request.cvKind {
                    Section {
                        Toggle(isOn: attaching) {
                            Text(Self.switchWords(of: kind))
                        }
                        .accessibilityIdentifier("import.support.attach")
                    } footer: {
                        Text("import.support.attach.footer")
                            .footerTextStyle()
                            .accessibilityIdentifier("import.support.attach.footer")
                    }
                }
                Section {
                    writing
                }
            }
            .formStyle(.grouped)
            .sheetTitleBar(
                Text("import.support.title"), button: .cancel, words: "import.support.cancel",
                actionIdentifier: "import.support.cancel"
            ) {
                cancel()
            }
        }
        .accessibilityIdentifier("import.support.sheet")
        .presentationSizing(.form)
        .task { await request.support.load() }
        .announce(request.support.announcement, words: { $0.words })
        .announce(request.support.copyConfirmation, words: { _ in "support.copied" })
    }

    /// What the last mail or share left to tell; then, with an account in Mail, writing; else the address to copy and the
    /// file to share.
    @ViewBuilder
    private var writing: some View {
        let support = request.support
        if let notice = support.notice {
            InlineNotice(tone: notice.tone.look, actions: []) {
                WholeWordsText(notice.words)
            }
            .accessibilityIdentifier("import.support.notice")
        }
        if support.offersMailWithFile {
            ActionRow("import.support.write") {
                request.write()
            }
            .accessibilityHint(Text("import.support.write.hint"))
            .accessibilityIdentifier("import.support.write")
            .mailPresentation(support.mail)
        }
        if support.offersAddressAndShare {
            WholeWordsText("support.noMail")
                .accessibilityIdentifier("import.support.noMail")
            ActionRow {
                copyToPasteboard(support.addressToCopy())
            } label: {
                if support.didCopyAddress {
                    Label("support.copied", symbol: .copied)
                } else {
                    Label("support.copyAddress", symbol: .copy)
                }
            }
            .accessibilityIdentifier("import.support.copyAddress")
            ActionRow("support.share", symbol: .share) {
                request.share()
            }
            .accessibilityIdentifier("import.support.share")
            .sharePresentation(support.share)
        }
    }

    private var attaching: Binding<Bool> {
        Binding(get: { request.attachesCV }, set: { request.setAttachesCV($0) })
    }

    /// The switch's words: the scan, or the PDF.
    static func switchWords(of kind: AttachableCV) -> LocalizedStringResource {
        switch kind {
        case .scan: "import.support.attach.scan"
        case .pdf: "import.support.attach.pdf"
        }
    }
}
