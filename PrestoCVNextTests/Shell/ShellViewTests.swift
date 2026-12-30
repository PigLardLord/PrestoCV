#if os(iOS)
@testable import PrestoCV
import PrestoCVComposition
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite("Shell: the bar's buttons and the ways to start lead where they say", .keyboardToItself)
struct ShellViewTests {
    private let blank = String(localized: "start.blank")
    private let examples = String(localized: "start.examples")

    @Test("The first run greets with its ways to start, and an empty CV opens the editor")
    func firstRunStartsBlank() async throws {
        try await ShellInProcess.show([]) { app in
            try await app.screen.waitToRead(String(localized: "firstRun.message"))
            for way in ["start.import", "start.examples", "start.blank"] {
                let words = String(localized: String.LocalizationValue(way))
                try await app.screen.wait(for: words)
                #expect(app.screen.frame(of: words).height >= 44, "\(words) is a tap target")
            }
            try app.screen.tap(blank)
            let editor = try await app.openEditor()
            #expect(editor.content.fullName.isEmpty)
            #expect(!app.screen.reads(String(localized: "firstRun.message")))
        }
    }

    @Test("The welcome reads first, then the import, the examples and an empty CV, and no list shows")
    func welcomeOrder() async throws {
        try await ShellInProcess.show([]) { app in
            // The welcome shows before the examples are read: their row is the last to come
            try await app.screen.wait(for: examples)
            let order = ["firstRun.title", "start.import", "start.examples", "start.blank"].map { key in
                let words = String(localized: String.LocalizationValue(key))
                return app.screen.names.firstIndex { $0.hasPrefix(words) }
            }
            let found = order.compactMap(\.self)
            #expect(found.count == 4 && found == found.sorted(), "\(app.screen.names)")
            #expect(!app.screen.shows(String(localized: "shell.empty.title")))
            #expect(!app.screen.shows(String(localized: "shell.add")))
        }
    }

    @Test("An example picked on the first run opens in the editor with its text, and Cancel opens none")
    func firstRunStartsFromAnExample() async throws {
        try await ShellInProcess.show([]) { app in
            let offered = try await examplesOffered(by: app)
            let example = try #require(offered.last)
            #expect(offered.count > 1)
            try await app.screen.wait(for: examples)
            try app.screen.tap(examples)
            try await app.screen.waitToRead(String(localized: "examples.footer"))
            for other in offered { #expect(app.screen.shows(other.title), "\(other.title) is offered") }
            try app.screen.tap(String(localized: "start.cancel"))
            try await app.screen.wait("The sheet goes") { !app.screen.reads(String(localized: "examples.footer")) }
            #expect(app.shell.editor == nil)

            try app.screen.tap(examples)
            try await app.screen.waitToRead(String(localized: "examples.footer"))
            try app.screen.tap(example.title)
            let editor = try await app.openEditor()
            #expect(editor.content.summary == example.summary)
        }
    }

    @Test("With no example to offer, the first run says so, and an empty CV still opens the editor")
    func noExamples() async throws {
        try await ShellInProcess.show([], arguments: ["-PrestoCVNextNoSamples"]) { app in
            try await app.screen.waitToRead(String(localized: "start.examples.unavailable"))
            #expect(!app.screen.shows(examples))
            try app.screen.tap(blank)
            let editor = try await app.openEditor()
            #expect(editor.content.fullName.isEmpty)
        }
    }

    @Test("Add opens the sheet of the ways to start, and an empty CV chosen there opens the editor")
    func newCVSheet() async throws {
        let add = String(localized: "shell.add")
        let choice = String(localized: "start.import")
        try await ShellInProcess.show([.foreman]) { app in
            try await app.screen.wait(for: "Site Foreman")
            try app.screen.tap(add)
            try await app.screen.waitToRead(choice)
            try app.screen.tap(blank)
            let editor = try await app.openEditor()
            #expect(editor.content.fullName.isEmpty)
            #expect(!app.screen.reads(choice))
        }
    }

    @Test("The sheet of the ways to start closes by its button, and opens nothing")
    func newCVSheetCloses() async throws {
        let choice = String(localized: "start.import")
        try await ShellInProcess.show([.foreman]) { app in
            try await app.screen.wait(for: "Site Foreman")
            try app.screen.tap(String(localized: "shell.add"))
            try await app.screen.waitToRead(choice)
            #expect(app.shell.showsNewCV)
            try app.screen.tap(String(localized: "export.close"))
            try await app.screen.wait("The sheet goes") { !app.shell.showsNewCV && !app.screen.reads(choice) }
            #expect(app.shell.editor == nil)
            #expect(app.shell.importer == nil)
        }
    }

    @Test("The import chosen in the sheet takes the detail's place")
    func importFromTheSheet() async throws {
        try await ShellInProcess.show([.foreman]) { app in
            try await app.screen.wait(for: "Site Foreman")
            try app.screen.tap(String(localized: "shell.add"))
            try await app.screen.waitToRead(String(localized: "start.import"))
            try app.screen.tap(String(localized: "start.import"))
            try await app.screen.wait("The import opens") { app.shell.importer != nil }
            try await app.screen.wait(for: String(localized: "import.pdf.button"))
            #expect(app.shell.editor == nil)
        }
    }

    @Test("After an import the notice opens the review over the editor, and Done closes it")
    func reviewOfAnImport() async throws {
        let done = String(localized: "import.done")
        let button = String(localized: "import.button")
        try await ShellInProcess.show([.foreman]) { app in
            try await app.screen.wait(for: "Site Foreman")
            try app.screen.tap(String(localized: "shell.add"))
            try await app.screen.waitToRead(String(localized: "start.import"))
            try app.screen.tap(String(localized: "start.import"))
            try await app.screen.wait("The import opens") { app.shell.importer != nil }
            try await app.screen.wait(for: String(localized: "import.pdf.button"))
            app.shell.importer?.text = """
                Ines Calloway
                Baker

                Experience
                Baker, Example Bakery, 2019 – 2024

                Zorblax
                A line under a heading no section has.
                """
            try await app.screen.tap(exactly: button)
            let editor = try await app.openEditor()
            #expect(editor.content.fullName == "Ines Calloway")

            let review = String(localized: "import.notice.review.label")
            try await app.screen.wait(for: review)
            #expect(app.shell.reviewSheet == nil)
            try app.screen.tap(review)
            try await app.screen.wait(for: done)
            #expect(app.shell.reviewSheet != nil)
            try app.screen.tap(done)
            try await app.screen.wait("The review goes") { app.shell.reviewSheet == nil && !app.screen.shows(done) }
            #expect(app.shell.editor != nil)
        }
    }

    @Test("Export opens its sheet over the editor, and its close button leads back")
    func exportSheet() async throws {
        let close = String(localized: "export.close")
        try await ShellInProcess.show([.foreman]) { app in
            _ = try await app.openFirst()
            try await app.screen.tap(exactly: String(localized: "editor.export"))
            try await app.screen.wait(for: close)
            #expect(app.shell.exportSheet != nil)
            try app.screen.tap(close)
            try await app.screen.wait("The sheet goes") { app.shell.exportSheet == nil && !app.screen.shows(close) }
            #expect(app.shell.editor != nil)
        }
    }

    @Test("Settings opens from the bar, and its X closes it")
    func settings() async throws {
        try await ShellInProcess.show([.foreman]) { app in
            try await app.screen.wait(for: "Site Foreman")
            let privacy = String(localized: "settings.privacy")
            #expect(!app.screen.shows(privacy))
            try app.screen.tap(String(localized: "settings.open"))
            try await app.screen.wait(for: privacy)
            try app.screen.tap(String(localized: "export.close"))
            try await app.screen.wait("Settings goes") { !app.shell.showsSettings && !app.screen.shows(privacy) }
        }
    }

    @Test("With no CV open the detail says how to open one")
    func placeholder() async throws {
        try await ScreenInProcess.show(DetailPlaceholderView()) { screen in
            try await screen.waitToRead(String(localized: "shell.nothing.title"))
            #expect(screen.reads(String(localized: "shell.nothing.message")))
        }
    }

    @Test(
        "The first run reads in the language of the person",
        arguments: [
            ("en", "Paste or import a CV", "From a PDF or a copied text"),
            ("es", "Pega o importa un CV", "Desde un PDF o un texto copiado"),
            ("fr", "Coller ou importer un CV", "À partir d’un PDF ou d’un texte copié"),
            ("de", "Lebenslauf einfügen oder importieren", "Aus einer PDF oder einem kopierten Text"),
            ("it", "Incolla o importa un CV", "Da un PDF o da un testo copiato"),
            ("pt", "Colar ou importar um CV", "De um PDF ou de um texto copiado"),
            ("es-ES", "Pegar o importar un CV", "Desde un PDF o un texto copiado"),
            ("pt-PT", "Colar ou importar um CV", "A partir de um PDF ou de um texto copiado"),
        ])
    func languages(tag: String, offer: String, detail: String) async throws {
        try await ShellInProcess.show([], locale: Locale(identifier: tag)) { app in
            try await app.screen.waitToRead(offer)
            #expect(app.screen.reads(detail))
        }
    }

    @Test("In dark mode the first run is drawn light on dark, and dark on light otherwise")
    func darkMode() async throws {
        func brightness(_ style: UIUserInterfaceStyle) async throws -> CGFloat {
            var found: CGFloat = -1
            try await ShellInProcess.show([], in: ScreenShape(style: style)) { app in
                try await app.screen.wait(for: blank)
                found = try Self.brightness(of: app.screen.window)
            }
            return found
        }
        #expect(try await brightness(.dark) < 0.3)
        #expect(try await brightness(.light) > 0.7)
    }

    /// The mean brightness of the window as it is drawn, from 0 to 1.
    private static func brightness(of window: UIWindow) throws -> CGFloat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let drawn = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let one = CGSize(width: 1, height: 1)
        let mean = UIGraphicsImageRenderer(size: one, format: format).image { context in
            context.cgContext.interpolationQuality = .high
            drawn.draw(in: CGRect(origin: .zero, size: one))
        }
        let data = try #require(mean.cgImage?.dataProvider?.data as Data?)
        return CGFloat(data.prefix(3).map(Int.init).reduce(0, +)) / (3 * 255)
    }

    private func examplesOffered(by app: ShellInProcess) async throws -> [ExampleChoice] {
        let firstRun = app.composition.screens.makeFirstRun()
        await firstRun.load()
        for case .examples(let offered) in firstRun.entries { return offered }
        return []
    }
}
#endif
