import PrestoCVPresentation
import SwiftUI

/// The alert that says why an import gave no draft, with one OK and nothing to cancel, or, for a camera the person
/// did not allow, Open Settings beside OK. A scan that gave no CV has Scan Again first (#916), and where the app may
/// be at fault there is Contact Support beside OK (#680). Its title names the problem, its message says what to do
/// instead. The view words each reason the import gives (R13).
struct ImportProblemAlert: ViewModifier {
    /// The problem to tell; none hides the alert.
    let problem: ImportProblem?
    /// What follows OK: the screen is ready for another try. SwiftUI can call it twice as the alert closes, the second
    /// time with the problem already cleared.
    let clear: () -> Void
    /// What Scan Again does: the camera opens from the screen's state, not from here.
    let scanAgain: () -> Void
    /// What Contact Support does: the sheet that writes to support opens from the screen's state, not from here.
    let contactSupport: () -> Void
    /// The last problem told, whose title the alert keeps while it closes, after the problem is cleared
    @State private var told: ImportProblem?
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .alert(Text(Self.title(of: problem ?? told ?? .empty)), isPresented: shown, presenting: problem) { problem in
                // Each button closes the alert, and the alert's closing clears the problem
                if problem.opensSettings, let settings = URL.appSettings {
                    Button("import.error.openSettings") { openURL(settings) }
                    Button("import.error.ok", role: .cancel) {}
                } else if problem.offersSupport || problem.offersAnotherScan {
                    if problem.offersAnotherScan {
                        Button("import.error.scanAgain") { scanAgain() }
                    }
                    Button("import.error.ok", role: .cancel) {}
                    if problem.offersSupport {
                        Button("import.error.contactSupport") { contactSupport() }
                    }
                } else {
                    Button("import.error.ok") {}
                }
            } message: { problem in
                Text(Self.message(of: problem))
            }
            .onChange(of: problem, initial: true) { _, problem in
                if let problem { told = problem }
            }
    }

    private var shown: Binding<Bool> {
        Binding(get: { problem != nil }, set: { shown in if !shown { clear() } })
    }

    // MARK: Words

    /// The alert's title: what went wrong, in a few words, its own for each problem.
    static func title(of problem: ImportProblem) -> LocalizedStringResource {
        switch problem {
        case .empty: "import.error.empty.title"
        case .tooLarge: "import.error.tooLarge.title"
        case .tooManyPages: "import.error.tooManyPages.title"
        case .encrypted: "import.error.encrypted.title"
        case .unreadable: "import.error.unreadable.title"
        case .noText: "import.error.noText.title"
        case .fileNotRead: "import.error.fileNotRead.title"
        case .notLinkedIn: "import.error.notLinkedIn.title"
        case .archiveUnreadable: "import.error.archiveUnreadable.title"
        case .archiveTooLarge: "import.error.archiveTooLarge.title"
        case .scanEmpty: "import.error.scanEmpty.title"
        case .scanTooManyPages: "import.error.scanPages.title"
        case .scanTooLarge: "import.error.scanTooLarge.title"
        case .scanFailed: "import.error.scanFailed.title"
        case .scanUnreadable: "import.error.scanUnreadable.title"
        case .cameraDenied: "import.error.camera.title"
        case .cameraRestricted: "import.error.cameraRestricted.title"
        }
    }

    /// The alert's message: why, and what the person can do instead.
    static func message(of problem: ImportProblem) -> LocalizedStringResource {
        switch problem {
        case .empty: "import.error.empty"
        case .tooLarge: "import.error.tooLarge"
        case .tooManyPages: "import.error.tooManyPages"
        case .encrypted: "import.error.encrypted"
        case .unreadable: "import.error.unreadable"
        case .noText: "import.error.noText"
        case .fileNotRead: "import.error.fileNotRead"
        case .notLinkedIn: "import.error.notLinkedIn"
        case .archiveUnreadable: "import.error.archiveUnreadable"
        case .archiveTooLarge: "import.error.archiveTooLarge"
        case .scanEmpty: "import.error.scanEmpty"
        case .scanTooManyPages: "import.error.scanPages"
        case .scanTooLarge: "import.error.scanTooLarge"
        case .scanFailed: "import.error.scanFailed"
        case .scanUnreadable: "import.error.scanUnreadable"
        case .cameraDenied: "import.error.camera"
        case .cameraRestricted: "import.error.cameraRestricted"
        }
    }
}
