#if os(iOS)
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit

/// The titles the editor gives its bar are whole in every language: the bar cuts a title that needs more room than it
/// has to "…". The editor of a new CV used to read "Neuer Leben…" in German (5-15c).
///
/// A cut title is drawn narrower than its text, so each check measures the text, in the font of the bar's title (small
/// and semibold, #696), against the width the bar gives it, over the top of the form and once the form has scrolled.
/// VoiceOver reads the whole text either way, which is the text measured.
@MainActor
@Suite("The bar's titles in every language")
struct BarTitleTests {
    /// As tall as a phone too, so that the form scrolls under the bar.
    private static let shape = ScreenShape(height: 844)

    @Test(
        "The title of a new CV is whole",
        arguments: [
            ("en", "New CV"), ("es", "Nuevo CV"), ("fr", "Nouveau CV"), ("de", "Lebenslauf"), ("it", "Nuovo CV"),
            ("pt", "Novo CV"), ("es-ES", "Nuevo CV"), ("pt-PT", "Novo CV"),
        ])
    func newCV(tag: String, title: String) async throws {
        try await ShellInProcess.show([], in: Self.shape, locale: Locale(identifier: tag)) { app in
            #expect(app.shell.open(.blank) == .left)
            try await expectWhole(title, in: app.screen)
        }
    }

    @Test("A new CV that is given a name reads with it in the bar, while it stays open")
    func newCVGivenAName() async throws {
        try await ShellInProcess.show([], in: Self.shape) { app in
            #expect(app.shell.open(.blank) == .left)
            let new = String(localized: "shell.bar.new")
            try await app.screen.wait("The bar reads \(new)") { Self.drawnWidth(of: new, in: app.screen) > 0 }

            let editor = try #require(app.shell.editor)
            editor.content.title = "Night Porter"
            try await app.screen.wait("The bar reads the name") {
                Self.drawnWidth(of: "Night Porter", in: app.screen) > 0
            }
            // A name alone is not enough for the store
            editor.content.fullName = "Mara Ellison"
            await editor.saveNow()
            try await app.waitForList(["Night Porter"])
            #expect(Self.drawnWidth(of: "Night Porter", in: app.screen) > 0, "Once the CV is stored")
            #expect(Self.drawnWidth(of: new, in: app.screen) == 0)
        }
    }

    /// The steps of the person: More, Rename, the name typed in the field, and back to the form, twice.
    @Test("A new CV renamed from the menu reads with each new name in the bar, while it stays open", .keyboardToItself)
    func newCVRenamedFromTheMenu() async throws {
        try await ShellInProcess.show([], in: Self.shape) { app in
            #expect(app.shell.open(.blank) == .left)
            let editor = try await app.openEditor()
            editor.content.fullName = "Mara Ellison"
            await editor.saveNow()

            for name in ["Night Porter", "Day Porter"] {
                try await rename(editor, to: name, in: app.screen)
                try await app.screen.wait("The bar reads \(name)") { Self.drawnWidth(of: name, in: app.screen) > 0 }
                await editor.saveNow()
                try await app.waitForList([name])
                #expect(Self.drawnWidth(of: name, in: app.screen) > 0, "Once \(name) is stored")
            }
            #expect(Self.drawnWidth(of: String(localized: "shell.bar.new"), in: app.screen) == 0)
        }
    }

    private func rename(_ editor: EditorViewModel, to name: String, in screen: ScreenInProcess) async throws {
        let field = String(localized: "editor.field.title")
        try await screen.choose(String(localized: "editor.menu.rename"), in: String(localized: "editor.menu.more"))
        try await screen.wait("The cursor goes to the title") { screen.hasTheCursor(field) }
        try screen.type(name, into: field)
        try await screen.wait("The name is kept") { editor.content.title == name }
        try await screen.leaveDetails(of: editor)
    }

    @Test(
        "The title of a CV without a name is whole",
        arguments: [
            ("en", "Untitled CV"), ("es", "CV sin título"), ("fr", "CV sans titre"), ("de", "Ohne Titel"),
            ("it", "CV senza titolo"), ("pt", "CV sem título"), ("es-ES", "CV sin título"),
            ("pt-PT", "CV sem título"),
        ])
    func nameless(tag: String, title: String) async throws {
        let nameless = SeededCV(id: "9D2C4B7E-5A1F-4E83-B6C0-2F7A8D9E1B34", title: "", name: "")
        try await ShellInProcess.show([nameless], in: Self.shape, locale: Locale(identifier: tag)) { app in
            try await app.waitForList([""])
            #expect(app.shell.open(.stored(try #require(app.list.rows.first).reference)) == .left)
            try await expectWhole(title, in: app.screen)
        }
    }

    private func expectWhole(_ title: String, in screen: ScreenInProcess) async throws {
        try await screen.wait("The bar reads \(title)") { Self.drawnWidth(of: title, in: screen) > 0 }
        let needed = Self.width(of: title)
        #expect(Self.drawnWidth(of: title, in: screen) + 1 >= needed, "Over the top of the form")

        try await screen.wait("The form is long enough to scroll") { Self.form(under: screen.window) != nil }
        let form = try #require(Self.form(under: screen.window))
        let top = form.contentOffset.y
        form.setContentOffset(CGPoint(x: 0, y: top + 200), animated: false)
        screen.window.layoutIfNeeded()
        try await screen.wait("The form has scrolled") { form.contentOffset.y > top + 100 }
        #expect(Self.drawnWidth(of: title, in: screen) + 1 >= needed, "Once the form has scrolled")
    }

    /// The width the bar gives the title, 0 while the bar does not show it. The form may read the same words, lower.
    private static func drawnWidth(of title: String, in screen: ScreenInProcess) -> CGFloat {
        guard let bar = bar(under: screen.window) else { return 0 }
        let place = UIAccessibility.convertToScreenCoordinates(bar.bounds, in: bar)
        return VoiceOverTree.elements(under: bar)
            .filter { $0.accessibilityLabel == title }
            .map(\.accessibilityFrame)
            .filter { place.contains(CGPoint(x: $0.midX, y: $0.midY)) }
            .map(\.width).max() ?? 0
    }

    private static func width(of title: String) -> CGFloat {
        let size = UIFont.preferredFont(
            forTextStyle: .subheadline, compatibleWith: UITraitCollection(preferredContentSizeCategory: shape.textSize)
        ).pointSize
        let font = UIFont.systemFont(ofSize: size, weight: .semibold)
        return (title as NSString).size(withAttributes: [.font: font]).width
    }

    /// The bar on top of the screen: the list's own stays behind the editor's.
    private static func bar(under window: UIWindow) -> UINavigationBar? {
        views(under: window, UINavigationBar.self).last { $0.window != nil && !$0.isHidden && $0.bounds.width > 0 }
    }

    private static func form(under window: UIWindow) -> UICollectionView? {
        views(under: window, UICollectionView.self).last { $0.contentSize.height > $0.bounds.height }
    }

    private static func views<Found: UIView>(under view: UIView, _ type: Found.Type) -> [Found] {
        (view as? Found).map { [$0] } ?? view.subviews.flatMap { views(under: $0, type) }
    }
}
#endif
