import PrestoCVPresentation
#if os(iOS)
import MessageUI
#else
import AppKit
#endif

/// Whether this device can write a mail from inside the app (#621). On iPhone and iPad it is MessageUI's answer: an
/// account in Mail. On a Mac it is whether the Compose Email service takes a new message, which the mail app the person
/// chose opens.
struct SystemMailAvailability: MailAvailability {
    @MainActor
    func canWriteMail() -> Bool {
        #if os(iOS)
        MFMailComposeViewController.canSendMail()
        #else
        NSSharingService(named: .composeEmail)?.canPerform(withItems: nil) ?? false
        #endif
    }
}
