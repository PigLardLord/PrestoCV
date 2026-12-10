import PrestoCVPresentation
import SwiftUI

/// The alert that says why an import gave no draft, with one OK and nothing to cancel. Its title names the problem, its
/// message says what to do instead. The view words each reason the import gives (R13).
struct ImportProblemAlert: ViewModifier {
    /// The problem to tell; none hides the alert.
    let problem: ImportProblem?
    /// What follows OK: the screen is ready for another try. SwiftUI can call it twice as the alert closes, the second
    /// time with the problem already cleared.
    let clear: () -> Void
    /// The last problem told, whose title the alert keeps while it closes, after the problem is cleared
    @State private var told: ImportProblem?

    func body(content: Content) -> some View {
        content
            .alert(Text(Self.title(of: problem ?? told ?? .empty)), isPresented: shown, presenting: problem) { _ in
                // OK closes the alert, and the alert's closing clears the problem
                Button("import.error.ok") {}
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
        }
    }
}
