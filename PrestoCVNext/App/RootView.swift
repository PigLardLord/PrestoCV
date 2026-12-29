import PrestoCVComposition
import PrestoCVPresentation
import SwiftUI

/// The first screen: it shows what the holder's composition has reached. While the composition is launching it shows the
/// loading state, when it failed the error screen with a retry, and when it is ready the shell. The identifiers name the
/// states for the UI tests. A file opened in the window from another app goes to the window's inbox, which hands it to
/// the shell once there is one (R5: the view forwards it and decides nothing).
struct RootView: View {
    /// The app's one composition holder, made once for the whole process
    let holder: CompositionHolder
    /// This window's files opened from another app
    @StateObject private var opened = OpenedFiles()

    var body: some View {
        content
            .task { holder.start() }
            .onOpenURL { opened.inbox.receive($0) }
    }

    @ViewBuilder
    private var content: some View {
        switch holder.phase {
        case .launching:
            LoadingView("root.loading")
                .accessibilityIdentifier("root.loading")
        case .ready(let composition):
            #if DEBUG
            // A Debug build launched for the UI tests shares and writes to support through stand-ins they can read,
            // scans through a stand-in of the camera, chooses LinkedIn's archive through a stand-in of the picker of
            // files, is handed a file as if another app opened it, puts a text on the clipboard as its own copy, and
            // starts in a stored CV
            ReadyShell(screens: composition.screens, settings: composition.settings, inbox: opened.inbox)
                .asksForARating(composition.screens.rating)
                .environment(\.sharesWithStandIn, composition.sharesWithStandIn)
                .environment(\.mailsWithStandIn, composition.mailsWithStandIn)
                .environment(\.cameraStandIn, composition.scanFixture?.pages)
                .environment(\.archivePickerStandIn, composition.archiveFixture?.file)
                .environment(\.startingCV, composition.startingCVFixture)
                .modifier(OpenedFileDelivery(fixture: composition.openedFile, inbox: opened.inbox))
                .modifier(PasteboardFixtureFill(fixture: composition.pasteboardFixture))
            #else
            ReadyShell(screens: composition.screens, settings: composition.settings, inbox: opened.inbox)
                .asksForARating(composition.screens.rating)
            #endif
        case .failed(let failure):
            CompositionFailedView(failure: failure, retry: holder.retry)
                .onAppear { opened.inbox.compositionFailed() }
        }
    }
}

/// The inbox of a window, made once: a state object takes its initial value as an autoclosure that SwiftUI runs only
/// when it keeps no object yet.
@MainActor
private final class OpenedFiles: ObservableObject {
    let inbox: OpenedFileInbox

    init() {
        inbox = Composition.makeOpenedFileInbox()
    }
}

/// The view models of the shell, made once. A state object takes its initial value as an autoclosure that SwiftUI runs
/// only when it keeps no object yet, so a pass over the body neither makes the models again nor reads the strings again.
@MainActor
private final class ShellModels: ObservableObject {
    let shell: ShellNavigationModel
    let list: CVListViewModel
    let firstRun: FirstRunViewModel
    let report: LegacyImportReportViewModel
    let settings: SettingsViewModel
    let licences: LicencesViewModel
    let diagnostics: DiagnosticsViewModel
    let tips: TipJarViewModel
    let support: SupportViewModel

    init(screens: ScreenFactory, settings factory: SettingsFactory) {
        settings = factory.makeSettings()
        licences = factory.makeLicences()
        diagnostics = factory.makeDiagnostics()
        tips = factory.makeTips()
        // The subject of a mail to support names the build in the app's language (R13)
        let subject: (String, String) -> String = { version, build in String(localized: "support.mail.subject \(version) \(build)") }
        support = factory.makeSupport(subject: subject)
        firstRun = screens.makeFirstRun()
        let untitled = String(localized: "shell.untitled")
        // The order and the punctuation of a title and its number are the translation's
        let numbered: @MainActor (String, Int) -> String = { title, number in
            String(localized: "shell.numbered \(title) \(number)")
        }
        // The editor's bar is narrower than the list, so it has words of its own for a CV with no name and a new one
        list = screens.makeCVList(
            untitled: untitled, barUntitled: String(localized: "shell.bar.untitled"),
            barNewCV: String(localized: "shell.bar.new"), numbered: numbered
        )
        // The report names the CVs as the list does
        report = screens.makeLegacyImportReport(untitled: untitled, numbered: numbered)
        // A copy is named as the list names one, in the language the app shows; a PDF's file in the language of its
        // document (R13)
        shell = screens.makeShell(
            list: list, firstRun: firstRun, copyTitle: { title in String(localized: "list.copy.title \(title)") },
            fileNamePattern: { language in ExportTitlePattern.pattern(in: language) },
            coachWords: { key in String(localized: String.LocalizationValue(key)) },
            coachCVWords: { key, language in CoachCVWords.text(for: key, in: language) },
            languageComesBefore: { LanguageName.comesBefore($0.tag, $1.tag, in: .current) },
            // The import's own Contact support screen, over the same file, mail and address as Settings (#680)
            support: { factory.makeSupport(subject: subject) }
        )
        shell.legacyReport = report
    }
}

/// The shell over the view models the composition's factory makes, once for as long as the shell is on screen (R4).
private struct ReadyShell: View {
    @StateObject private var models: ShellModels
    /// The window's inbox, told once the shell is there
    let inbox: OpenedFileInbox

    init(screens: ScreenFactory, settings: SettingsFactory, inbox: OpenedFileInbox) {
        _models = StateObject(wrappedValue: ShellModels(screens: screens, settings: settings))
        self.inbox = inbox
    }

    var body: some View {
        ShellView(
            shell: models.shell, list: models.list, firstRun: models.firstRun, report: models.report,
            settings: models.settings, licences: models.licences, diagnostics: models.diagnostics,
            tips: models.tips, support: models.support
        )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("root.ready")
            .task { inbox.shellReady(models.shell) }
            #if DEBUG
            .modifier(StartInCV(shell: models.shell))
            #endif
    }
}

#if DEBUG
extension EnvironmentValues {
    /// The stored CV the shell opens once it shows, in a Debug build launched with `-PrestoCVNextStartInCV`.
    @Entry fileprivate var startingCV: StartingCVFixture?
}

/// Opens the CV of the fixture the first time the shell shows, and never again: the way back to the list stays.
private struct StartInCV: ViewModifier {
    let shell: ShellNavigationModel
    @Environment(\.startingCV) private var startingCV
    @State private var hasStarted = false

    func body(content: Content) -> some View {
        content.onAppear {
            guard !hasStarted else { return }
            hasStarted = true
            startingCV?.open(in: shell)
        }
    }
}

/// Hands the window the PDF of a Debug build launched with `-PrestoCVNextOpenedFile` each time it becomes active, as if
/// another app opened it there; the fixture decides, the view forwards the phase.
private struct OpenedFileDelivery: ViewModifier {
    let fixture: OpenedFileFixture?
    let inbox: OpenedFileInbox
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.onChange(of: scenePhase, initial: true) { _, phase in
            fixture?.sceneChanged(isActive: phase == .active, inbox: inbox)
        }
    }
}

/// Puts the text of a Debug build launched with `-PrestoCVNextPasteboard` on the clipboard as the app's own copy, once
/// the shell shows; the fixture decides, the view gives it the app's copy to the clipboard.
private struct PasteboardFixtureFill: ViewModifier {
    let fixture: PasteboardFixture?

    func body(content: Content) -> some View {
        content.onAppear { fixture?.fill(through: copyToPasteboard) }
    }
}
#endif
