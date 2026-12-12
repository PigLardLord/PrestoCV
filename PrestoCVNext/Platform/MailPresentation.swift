import PrestoCVPresentation
import SwiftUI
#if os(iOS)
import MessageUI
import UIKit
#else
import AppKit
#endif

extension View {
    /// Shows the system's composer for `mail` while it is set (#621): on iPhone and iPad the composer of MessageUI over
    /// whatever the window shows on top, with the file attached from its bytes; on a Mac a new message of the mail app,
    /// through the Compose Email service, with the copy of the file attached. The person can remove the attachment there
    /// before they send. The composer ends the mail when it closes. A mail is shown once: a view update with the same mail
    /// shows nothing new.
    ///
    /// A Debug build launched for the UI tests shows a stand-in instead (`mailsWithStandIn`): the system's composer runs in
    /// another process, which the tests cannot read or drive.
    func mailPresentation(_ mail: SupportMail?) -> some View {
        modifier(MailPresentation(mail: mail))
    }
}

private struct MailPresentation: ViewModifier {
    let mail: SupportMail?
    #if DEBUG
    @Environment(\.mailsWithStandIn) private var mailsWithStandIn
    /// The mail the stand-in shows, held until its sheet has closed: the screen lets go of it when it begins to close
    @State private var shown: SupportMail?
    #endif

    func body(content: Content) -> some View {
        #if DEBUG
        if mailsWithStandIn {
            content
                .sheet(item: standIn, onDismiss: standInDismissed) { MailStandIn(mail: $0) }
                .onChange(of: mail?.id) { if let mail { shown = mail } }
        } else {
            content.background(SystemComposer(mail: mail))
        }
        #else
        content.background(SystemComposer(mail: mail))
        #endif
    }

    #if DEBUG
    /// The stand-in closed by a swipe is a mail closed without sending; after a choice, the mail has already finished
    /// with that choice, and this does nothing.
    private var standIn: Binding<SupportMail?> {
        Binding(get: { mail }, set: { value in
            if value == nil { mail?.finish(.cancelled) }
        })
    }

    /// The sheet has finished closing, as the composer has on a device: the mail ends now, and the screen tells it.
    private func standInDismissed() {
        shown?.end(.cancelled)
        shown = nil
    }
    #endif
}

/// The mail the presenter has shown last; weak, so that it never keeps a mail, or its copy of the file, alive.
@MainActor
private final class ShownMail {
    weak var shown: SupportMail?
}

// MARK: - iOS

#if os(iOS)
/// An empty view behind the view: the composer is presented over whatever the window shows on top, as the share sheet is.
private struct SystemComposer: UIViewRepresentable {
    let mail: SupportMail?

    func makeCoordinator() -> ShownMail { ShownMail() }

    func makeUIView(context: Context) -> UIView {
        UIView()
    }

    func updateUIView(_ anchor: UIView, context: Context) {
        guard let mail, context.coordinator.shown !== mail else { return }
        context.coordinator.shown = mail
        // A mail the screen let go of, as it was left, is not shown: its copy is gone
        guard mail.presented() else { return }
        guard MFMailComposeViewController.canSendMail(), let presenter = Self.topmost(over: anchor),
              !presenter.isBeingDismissed else {
            // No account in Mail any more, or nothing to show it from: the mail ends as failed, after this update, so that
            // its copy goes and the screen says the email could not be prepared
            Task { mail.end(.failed) }
            return
        }
        let composer = MFMailComposeViewController()
        composer.setToRecipients([mail.recipient])
        composer.setSubject(mail.subject)
        for attachment in mail.attachments {
            composer.addAttachmentData(attachment.data, mimeType: attachment.mimeType, fileName: attachment.fileName)
        }
        // The composer holds its delegate weakly: the delegate keeps itself until the mail ends
        let end = ComposerEnd(mail: mail, composer: composer)
        composer.mailComposeDelegate = end
        presenter.present(composer, animated: true)
    }

    /// The view controller the window shows on top, which is the one a new presentation must start from; nil when the
    /// view is in no window.
    private static func topmost(over anchor: UIView) -> UIViewController? {
        var top = anchor.window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

/// Ends one mail when its composer is done, and closes the composer. The composer holds its delegate weakly, and the view
/// that showed it may go meanwhile: `open` keeps each delegate, with its mail and its copy of the file, until the mail
/// ends. MessageUI does not mark its delegate call as made on the main actor, so the end goes there.
@MainActor
private final class ComposerEnd: NSObject, MFMailComposeViewControllerDelegate {
    private static var open: Set<ComposerEnd> = []
    private var mail: SupportMail?
    private weak var composer: MFMailComposeViewController?

    init(mail: SupportMail, composer: MFMailComposeViewController) {
        self.mail = mail
        self.composer = composer
        super.init()
        Self.open.insert(self)
    }

    /// The composer closes first, and the mail ends once it has finished closing: what the screen tells and the focus
    /// that moves to it come after the dismissal, not while the screen changes.
    private func end(_ result: SupportMailResult) {
        guard let mail else { return }
        mail.finish(result)
        guard let composer, composer.presentingViewController != nil else {
            finished(mail, result)
            return
        }
        composer.dismiss(animated: true) { [self] in
            Task { @MainActor in self.finished(mail, result) }
        }
    }

    private func finished(_ ended: SupportMail, _ result: SupportMailResult) {
        ended.end(result)
        mail = nil
        Self.open.remove(self)
    }

    nonisolated func mailComposeController(
        _ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: (any Error)?
    ) {
        // Worked out here, so that only a Sendable value goes to the main actor; the result decides what is told
        let ended = SupportMailResult(composerResult: result.rawValue, failed: error != nil)
        Task { @MainActor in self.end(ended) }
    }
}
#else

// MARK: - macOS

/// An empty view behind the view; a Mac opens the new message in the mail app, not over the window.
private struct SystemComposer: NSViewRepresentable {
    let mail: SupportMail?

    func makeCoordinator() -> ShownMail { ShownMail() }

    func makeNSView(context: Context) -> NSView {
        NSView()
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard let mail, context.coordinator.shown !== mail else { return }
        context.coordinator.shown = mail
        guard mail.presented() else { return }
        let items: [Any] = mail.attachments.map(\.url)
        guard let service = NSSharingService(named: .composeEmail), service.canPerform(withItems: items) else {
            Task { mail.end(.failed) }
            return
        }
        service.recipients = [mail.recipient]
        service.subject = mail.subject
        // The service holds its delegate weakly: the delegate keeps itself until the mail ends
        let end = ComposeEmailEnd(mail: mail, service: service)
        service.delegate = end
        service.perform(withItems: items)
    }
}

/// Ends one mail when the Compose Email service has handed the message to the mail app, or failed to. The service holds
/// its delegate weakly, so `open` keeps each delegate, with its service, its mail and its copy of the file, until the
/// mail ends. AppKit does not mark its delegate calls as made on the main actor, so each end goes there.
@MainActor
private final class ComposeEmailEnd: NSObject, NSSharingServiceDelegate {
    private static var open: Set<ComposeEmailEnd> = []
    private var mail: SupportMail?
    private var service: NSSharingService?

    init(mail: SupportMail, service: NSSharingService) {
        self.mail = mail
        self.service = service
        super.init()
        Self.open.insert(self)
    }

    private func end(_ result: SupportMailResult) {
        mail?.end(result)
        mail = nil
        service = nil
        Self.open.remove(self)
    }

    nonisolated func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        // The mail app took the message: the person sends it from there, and the app cannot know whether they do
        Task { @MainActor in self.end(.handedOver) }
    }

    nonisolated func sharingService(
        _ sharingService: NSSharingService, didFailToShareItems items: [Any], error: any Error
    ) {
        Task { @MainActor in self.end(.failed) }
    }
}
#endif

// MARK: - The stand-in of the UI tests

#if DEBUG
extension EnvironmentValues {
    /// True when a mail to support shows the stand-in instead of the system's composer: set at the root of a Debug build
    /// that was launched with the UI tests' argument for it.
    @Entry var mailsWithStandIn = false
}

/// What the UI tests see in place of the system's composer: the recipient, the subject, the attachment's name and its
/// text, and the ways a composer ends. Its texts are for the tests, in no catalog.
private struct MailStandIn: View {
    let mail: SupportMail

    var body: some View {
        List {
            Text(verbatim: mail.recipient)
                .accessibilityIdentifier("mail.standIn.recipient")
            Text(verbatim: mail.subject)
                .accessibilityIdentifier("mail.standIn.subject")
            Text(verbatim: mail.attachment.fileName)
                .accessibilityIdentifier("mail.standIn.fileName")
            Text(verbatim: String(decoding: mail.attachment.data, as: UTF8.self))
                .font(.footnote.monospaced())
                .accessibilityIdentifier("mail.standIn.attachment")
            // The attachments after the support file, by their place: the name and the media type
            ForEach(Array(mail.attachments.dropFirst().enumerated()), id: \.offset) { offset, attachment in
                Text(verbatim: attachment.fileName)
                    .accessibilityIdentifier("mail.standIn.fileName.\(offset + 2)")
                Text(verbatim: attachment.mimeType)
                    .accessibilityIdentifier("mail.standIn.mimeType.\(offset + 2)")
            }
            Button { mail.finish(.sent) } label: { Text(verbatim: "Send") }
                .accessibilityIdentifier("mail.standIn.send")
            Button { mail.finish(.saved) } label: { Text(verbatim: "Save draft") }
                .accessibilityIdentifier("mail.standIn.save")
            Button { mail.finish(.failed) } label: { Text(verbatim: "Fail") }
                .accessibilityIdentifier("mail.standIn.fail")
            Button(role: .cancel) { mail.finish(.cancelled) } label: { Text(verbatim: "Cancel") }
                .accessibilityIdentifier("mail.standIn.cancel")
        }
        // The mail is taken once the stand-in shows, as the system's composer takes it right before it shows
        .onAppear { _ = mail.presented() }
    }
}
#endif
