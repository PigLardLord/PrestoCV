/// Whether this device can write a mail from inside the app (#621): an account in Mail on iPhone and iPad, a mail app that
/// takes a new message on a Mac. The Contact support screen asks it each time it opens, as the person may add an account
/// meanwhile; asking is the app's own (MessageUI on iOS, AppKit on a Mac), so its platform layer gives the answer, as it
/// gives the background time.
public protocol MailAvailability: Sendable {
    /// True when a mail written in the app can be handed to the system now.
    @MainActor func canWriteMail() -> Bool
}
