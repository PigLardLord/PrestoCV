import PrestoCVPresentation
import SwiftUI

/// The sheet Contact Support opens from the alert of a failed import (#680): what goes with the mail, one switch that
/// attaches the CV, off, offered only when the app kept one, and the way to write: the mail with the support file, or,
/// with no account in Mail, the address to copy and the file to share. The model decides what to offer (R5); each
/// control is a plain system control, for the design system to convert.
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
            .navigationTitle(Text("import.support.title"))
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("import.support.cancel") { cancel() }
                        .accessibilityIdentifier("import.support.cancel")
                }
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
            InlineNotice(actions: []) {
                WholeWordsText(notice.words)
            }
            .accessibilityIdentifier("import.support.notice")
        }
        if support.offersMailWithFile {
            Button {
                request.write()
            } label: {
                Text("import.support.write")
                    .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityHint(Text("import.support.write.hint"))
            .accessibilityIdentifier("import.support.write")
            .mailPresentation(support.mail)
        }
        if support.offersAddressAndShare {
            WholeWordsText("support.noMail")
                .accessibilityIdentifier("import.support.noMail")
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
            .accessibilityIdentifier("import.support.copyAddress")
            Button {
                request.share()
            } label: {
                Label("support.share", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: TapTarget.minimumHeight, alignment: .leading)
                    .contentShape(Rectangle())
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
