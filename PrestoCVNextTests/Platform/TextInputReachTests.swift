#if os(iOS)
@testable import PrestoCV
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite("A field's reach puts the cursor in that field's own text input", .keyboardToItself)
struct TextInputReachTests {
    /// What the form's focus held last, as its screen saw it change, and the way to that focus.
    @MainActor
    private final class Seen {
        var focus: String?
        var keyboard: FocusState<String?>.Binding?
    }

    /// A line and a paragraph under each other, as two fields of a form, and under them a field that shows no text
    /// input. Each has its reach, and the two text inputs answer to the form's focus by their names.
    private struct Fields: View {
        let line: TextInputReach
        let paragraph: TextInputReach
        let bare: TextInputReach
        let seen: Seen
        @State private var text = "Baker"
        @FocusState private var keyboard: String?

        var body: some View {
            VStack {
                VStack {
                    Text(verbatim: "Role")
                    TextField(text: $text) { Text(verbatim: "Role") }
                        .focused($keyboard, equals: "line")
                }
                .textInput(reachedBy: line)
                VStack {
                    Text(verbatim: "Summary")
                    TextEditor(text: $text)
                        .frame(height: 100)
                        .focused($keyboard, equals: "paragraph")
                }
                .textInput(reachedBy: paragraph)
                Text(verbatim: "Level")
                    .frame(height: 44)
                    .textInput(reachedBy: bare)
            }
            .onChange(of: keyboard) { _, name in seen.focus = name }
            .onAppear { seen.keyboard = $keyboard }
        }
    }

    /// A text field, and over it a scroll view whose content is one field that shows no text input and covers the
    /// text field's place.
    private struct Layers: View {
        let over: TextInputReach
        @State private var text = "Baker"

        var body: some View {
            ZStack {
                TextField(text: $text) { Text(verbatim: "Role") }
                ScrollView {
                    Color.clear
                        .frame(height: 4000)
                        .textInput(reachedBy: over)
                }
            }
        }
    }

    @Test("Each field's reach takes the text input of its own field, a line or a paragraph")
    func takesItsOwnTextInput() async throws {
        let line = TextInputReach(), paragraph = TextInputReach()
        let window = try show(Fields(line: line, paragraph: paragraph, bare: TextInputReach(), seen: Seen()))
        defer { close(window) }
        let lineInput: UITextField = try await input(in: window)
        let paragraphInput: UITextView = try await input(in: window)

        #expect(paragraph.startTyping())
        #expect(paragraphInput.isFirstResponder)
        #expect(!lineInput.isFirstResponder)

        #expect(line.startTyping())
        #expect(lineInput.isFirstResponder)
        #expect(!paragraphInput.isFirstResponder)

        #expect(line.startTyping(), "A text input that has the cursor keeps it")
        #expect(lineInput.isFirstResponder)
    }

    @Test("The form's focus follows the cursor to the field by its name")
    func theFormsFocusFollows() async throws {
        let line = TextInputReach(), paragraph = TextInputReach(), seen = Seen()
        let window = try show(Fields(line: line, paragraph: paragraph, bare: TextInputReach(), seen: seen))
        defer { close(window) }
        let _: UITextField = try await input(in: window)
        let _: UITextView = try await input(in: window)

        #expect(line.startTyping())
        let followedToTheLine = await holds { seen.focus == "line" }
        #expect(followedToTheLine, "The form's focus holds \(seen.focus ?? "nothing")")

        #expect(paragraph.startTyping())
        let followedToTheParagraph = await holds { seen.focus == "paragraph" }
        #expect(followedToTheParagraph, "The form's focus holds \(seen.focus ?? "nothing")")
    }

    @Test("A field that shows no text input, and a reach that stands behind no field, take none")
    func takesNoneWhereTheFieldShowsNone() async throws {
        let bare = TextInputReach()
        let window = try show(Fields(line: TextInputReach(), paragraph: TextInputReach(), bare: bare, seen: Seen()))
        defer { close(window) }
        let lineInput: UITextField = try await input(in: window)
        let paragraphInput: UITextView = try await input(in: window)

        #expect(!bare.startTyping())
        #expect(!TextInputReach().startTyping())
        #expect(!lineInput.isFirstResponder)
        #expect(!paragraphInput.isFirstResponder)
    }

    @Test("Where a reach takes no text input the form's focus gets the field's name, and only there")
    func movesTheFormsFocusWhereItTakesNone() async throws {
        let paragraph = TextInputReach(), bare = TextInputReach(), seen = Seen()
        let window = try show(Fields(line: TextInputReach(), paragraph: paragraph, bare: bare, seen: seen))
        defer { close(window) }
        let lineInput: UITextField = try await input(in: window)
        let paragraphInput: UITextView = try await input(in: window)
        let keyboard = try #require(seen.keyboard)

        bare.startTyping(orMove: keyboard, to: "line")
        let movedToTheLine = await holds { seen.focus == "line" && lineInput.isFirstResponder }
        #expect(movedToTheLine, "The form's focus holds \(seen.focus ?? "nothing")")

        paragraph.startTyping(orMove: keyboard, to: "line")
        let wentToTheParagraph = await holds { seen.focus == "paragraph" }
        #expect(wentToTheParagraph, "The form's focus holds \(seen.focus ?? "nothing")")
        #expect(paragraphInput.isFirstResponder)
        #expect(!lineInput.isFirstResponder)
    }

    /// A sheet's field can stand over a field of the form under it: the reach looks no further than its own form.
    @Test("A reach takes no text input outside the scroll view of its own field")
    func staysInsideItsScrollView() async throws {
        let over = TextInputReach()
        let window = try show(Layers(over: over))
        defer { close(window) }
        let under: UITextField = try await input(in: window)

        #expect(!over.startTyping())
        #expect(!under.isFirstResponder)
    }

    // MARK: The window

    private func show(_ view: some View) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        window.showForTheTest()
        return window
    }

    private func close(_ window: UIWindow) {
        window.endEditing(true)
        window.isHidden = true
    }

    /// The window's text input of the kind asked for, once it is laid out.
    private func input<Input: UIView>(in window: UIWindow) async throws -> Input {
        var found: Input?
        for _ in 0..<200 where found == nil {
            try await Task.sleep(for: .milliseconds(25))
            window.layoutIfNeeded()
            found = views(of: Input.self, in: window).first { $0.bounds.height > 0 }
        }
        return try #require(found)
    }

    private func views<Kind: UIView>(of kind: Kind.Type, in view: UIView) -> [Kind] {
        view.subviews.flatMap { subview in (subview as? Kind).map { [$0] } ?? views(of: kind, in: subview) }
    }

    /// Whether the condition comes to hold within five seconds.
    private func holds(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<200 where !condition() {
            do { try await Task.sleep(for: .milliseconds(25)) } catch { return false }
        }
        return condition()
    }
}
#endif
