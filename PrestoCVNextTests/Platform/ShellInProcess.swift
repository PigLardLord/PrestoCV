#if os(iOS)
@testable import PrestoCV
import PrestoCVComposition
import PrestoCVPresentation
import SwiftUI
import Testing

/// A clipboard that keeps each text copied, in order.
@MainActor
final class ClipboardInProcess: TextCopying {
    private(set) var copied: [String] = []

    func copy(_ text: String) { copied.append(text) }
}

/// The whole app after its launch, as `RootView` makes it, on a store of its own that holds the CVs a test gives it:
/// the list, the editor and the sheets a person moves between.
@MainActor
struct ShellInProcess {
    let composition: Composition
    let shell: ShellNavigationModel
    let list: CVListViewModel
    let screen: ScreenInProcess
    /// The name of the store, when the test gave it one.
    let storage: String?
    /// The scene the app stands in: in front until a test sends it to the background.
    let scene: SceneInProcess
    /// What the person copied in the app: the system's clipboard is every test's.
    let clipboard: ClipboardInProcess

    /// `storage` names a store whose folder a test reaches with `storeFolder(of:)`; without it the store has no name.
    static func show(
        _ cvs: [SeededCV], files: [String: String] = [:], storage: String? = nil, arguments: [String] = [],
        in shape: ScreenShape = .phone, locale: Locale = .current,
        _ body: (ShellInProcess) async throws -> Void
    ) async throws {
        let seed = cvs.isEmpty && files.isEmpty ? [] : try SeededCV.arguments(cvs, others: files)
        let composition = try await ScreenInProcess.composition(
            (storage.map { ["-PrestoCVNextStorage", $0] } ?? ["-PrestoCVNextEmptyStorage"]) + seed + arguments)
        let screens = composition.screens
        let settings = composition.settings
        // The titles of a nameless CV and of a new one, in the language of the screens, as the app's scene gives them
        func words(_ key: String.LocalizationValue) -> String {
            String(localized: LocalizedStringResource(key, locale: locale))
        }
        let untitled = words("shell.untitled")
        let numbered: @MainActor (String, Int) -> String = { String(localized: "shell.numbered \($0) \($1)") }
        let subject: (String, String) -> String = { String(localized: "support.mail.subject \($0) \($1)") }
        let firstRun = screens.makeFirstRun()
        let list = screens.makeCVList(
            untitled: untitled, barUntitled: words("shell.bar.untitled"),
            barNewCV: words("shell.bar.new"), numbered: numbered)
        let report = screens.makeLegacyImportReport(untitled: untitled, numbered: numbered)
        let clipboard = ClipboardInProcess()
        let shell = screens.makeShell(
            list: list, firstRun: firstRun, copyTitle: { String(localized: "list.copy.title \($0)") },
            fileNamePattern: { ExportTitlePattern.pattern(in: $0) },
            coachWords: { key, language in CoachCVWords.text(for: key, in: language) },
            languageComesBefore: { LanguageName.comesBefore($0.tag, $1.tag, in: .current) },
            clipboard: clipboard,
            support: { settings.makeSupport(subject: subject) })
        shell.legacyReport = report
        let scene = SceneInProcess()
        let view = InScene(scene: scene, content: ShellView(
            shell: shell, list: list, firstRun: firstRun, report: report, settings: settings.makeSettings(),
            licences: settings.makeLicences(), diagnostics: settings.makeDiagnostics(), tips: settings.makeTips(),
            support: settings.makeSupport(subject: subject)))
            .environment(\.sharesWithStandIn, composition.sharesWithStandIn)
            .environment(\.cameraStandIn, composition.scanFixture?.pages)
            .environment(\.locale, locale)
        try await ScreenInProcess.show(view, in: shape) { screen in
            try await body(ShellInProcess(
                composition: composition, shell: shell, list: list, screen: screen, storage: storage,
                scene: scene, clipboard: clipboard))
        }
    }

    /// The folder of the CV files of the store a launch names `storage`.
    static func storeFolder(of storage: String) -> URL {
        FileManager.default.temporaryDirectory.appending(path: "PrestoCVNextFixture-\(storage)/Store")
    }

    /// Writes `cv` into the store, which the launch named, without telling the app.
    func putInTheStore(_ cv: SeededCV) throws {
        let folder = Self.storeFolder(of: try #require(storage))
        try Data(try cv.file().utf8).write(to: folder.appending(path: cv.fileName))
    }

    /// Runs `body` while the store, which the launch named, can be read and refuses every write, then lets it write
    /// again. A count of writes to refuse would not do: each read of the list first stores every open editor once
    /// more, so how many writes a step makes depends on when the list is read.
    func refusingWrites(_ body: () async throws -> Void) async throws {
        let folder = Self.storeFolder(of: try #require(storage)).path()
        try await listIsShown()
        let files = FileManager.default
        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
        defer {
            do {
                try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder)
            } catch {
                Issue.record(error, "The store's folder stays closed to writes")
            }
        }
        try await body()
    }

    /// Opens the only CV or the latest one, once the list shows it, and gives back its editor once its form is there.
    func openFirst(sourceLocation: SourceLocation = #_sourceLocation) async throws -> EditorViewModel {
        try await listIsShown(sourceLocation: sourceLocation)
        let row = try #require(list.latest ?? list.rows.first, sourceLocation: sourceLocation)
        _ = shell.open(.stored(row.reference))
        return try await openEditor(sourceLocation: sourceLocation)
    }

    /// Opens the export of the latest CV with `button`, the Export PDF of its card. The list of an iPad has rows and no
    /// card: there the shell does what the button asks of it.
    func exportLatest(with button: String, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await listIsShown(sourceLocation: sourceLocation)
        if ListDevice.current == .phone {
            try await screen.tap(exactly: button, sourceLocation: sourceLocation)
        } else {
            shell.openThenExport(try #require(list.latest, sourceLocation: sourceLocation).reference)
        }
    }

    /// The editor on screen, once its form shows: the card of the person is always its first row.
    func openEditor(sourceLocation: SourceLocation = #_sourceLocation) async throws -> EditorViewModel {
        try await screen.wait(
            "The form opens; the shell has \(shell.editor == nil ? "no" : "an") editor in \(shell.preferredColumn)",
            sourceLocation: sourceLocation
        ) { shell.editor.map { screen.showsTheCard(of: $0) } ?? false }
        return try #require(shell.editor, sourceLocation: sourceLocation)
    }

    /// Reads the store again and waits until the list holds just the CVs titled `titles`. A read that a newer one
    /// overtakes shows nothing, so the end of `load()` alone does not say that the list is up to date.
    func waitForList(_ titles: Set<String>, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        await list.load()
        try await screen.wait("The list holds \(titles.sorted())", sourceLocation: sourceLocation) {
            Set(list.rows.map(\.title)) == titles
        }
        showRows()
    }

    /// Waits until the list has read a store that holds CVs, and shows them.
    private func listIsShown(sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await screen.wait("The list has a CV", sourceLocation: sourceLocation) { !list.rows.isEmpty }
        showRows()
    }

    /// Runs the update that SwiftUI owes after the rows changed. The first rows take the place of the loading
    /// view, and the shell closes the editor of a CV that has gone: later, either would act on what the test does next.
    private func showRows() {
        screen.window.setNeedsLayout()
        screen.window.rootViewController?.view.setNeedsLayout()
        screen.window.layoutIfNeeded()
    }

    /// The first CV the list names `title`, as the store holds it now: read by an editor of its own, which writes
    /// nothing.
    func stored(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) async throws -> EditorViewModel {
        await list.load()
        try await screen.wait("\(title) is listed", sourceLocation: sourceLocation) {
            list.rows.contains { $0.title == title }
        }
        let row = try #require(
            list.rows.first { $0.title == title }, "\(title) is stored among \(list.rows.map(\.title))",
            sourceLocation: sourceLocation)
        let reader = composition.screens.makeEditor(start: .stored(row.reference), copyTitle: { $0 }, storeChanged: {})
        await reader.load()
        return reader
    }
}

extension ShellInProcess {
    /// Answers the first question of a new chat of the coach, the language of the CV: the one at `index`, the app's own
    /// when it is left out.
    func pickTheLanguage(at index: Int = 0, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await screen.wait("The chat asks for the language", sourceLocation: sourceLocation) {
            shell.coach?.status == .choosingLanguage
        }
        let offered = try #require(shell.coach?.languages, sourceLocation: sourceLocation)
        try #require(offered.indices.contains(index), sourceLocation: sourceLocation)
        let name = LanguageName.alone(offered[index].language.tag, in: .current)
        try await screen.wait(for: name, sourceLocation: sourceLocation)
        try await screen.tap(exactly: name, sourceLocation: sourceLocation)
    }

    /// Answers the second question, the language of the questions, for a CV that is not in the app's own: that of the
    /// CV or the app's.
    func pickTheQuestionsLanguage(ofTheCV: Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await screen.wait(
            for: String(localized: "coach.question.questionsLanguage"), sourceLocation: sourceLocation)
        let offered = try #require(shell.coach?.questionsLanguages, sourceLocation: sourceLocation)
        try #require(offered.count == 2, sourceLocation: sourceLocation)
        let name = LanguageName.alone(offered[ofTheCV ? 0 : 1].language.tag, in: .current)
        // The answer to the first question has the name of the CV's language too, and stands above it
        let pick = try #require(
            VoiceOverTree.elements(under: screen.front).last { $0.accessibilityLabel == name },
            sourceLocation: sourceLocation)
        #expect(pick.accessibilityActivate(), "\(name) takes the tap", sourceLocation: sourceLocation)
    }
}

/// The page of the personal details, which the card at the top of the editor's form opens.
extension ScreenInProcess {
    /// Taps the card, and waits until the page shows the fields.
    func openDetails(of editor: EditorViewModel, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await tap(exactly: Self.card(of: editor), sourceLocation: sourceLocation)
        let title = String(localized: "editor.field.title")
        try await wait("The page of the details opens", sourceLocation: sourceLocation) { self.text(in: title) != nil }
    }

    /// Goes back from the page, and waits until the form alone is on the screen.
    func leaveDetails(of editor: EditorViewModel, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        editor.closeDetails()
        let title = String(localized: "editor.field.title")
        try await wait("The form is back", sourceLocation: sourceLocation) {
            self.text(in: title) == nil && self.showsTheCard(of: editor)
        }
    }

    func showsTheCard(of editor: EditorViewModel) -> Bool {
        names.contains(Self.card(of: editor))
    }

    /// What VoiceOver reads of the card.
    static func card(of editor: EditorViewModel) -> String {
        editor.nameCard.spoken(placeholder: String(localized: "editor.card.placeholder"))
    }
}

/// The scene of an app shown in process, whose phase a test changes.
@MainActor
@Observable
final class SceneInProcess {
    var phase = ScenePhase.active
}

/// `content` in the phase its scene is in.
private struct InScene<Content: View>: View {
    let scene: SceneInProcess
    let content: Content

    var body: some View { content.environment(\.scenePhase, scene.phase) }
}
#endif
