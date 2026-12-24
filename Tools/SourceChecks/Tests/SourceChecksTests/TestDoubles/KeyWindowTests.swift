import Foundation
import Testing

/// The tests of the app run side by side in one process, which has one key window: a test that makes its own window key
/// takes the cursor and the keyboard from the test that types. `UIWindow.showForTheTest()` shows a window, and makes it key
/// only for the test that has the keyboard to itself.
@Suite("Key window - only the test that has the keyboard takes it")
struct KeyWindowTests {

    /// The one file that may make a window key
    private static let support = "PrestoCVNextTests/Platform/KeyboardToItself.swift"

    @Test("No test makes its window key itself: it shows it with showForTheTest()")
    func windowsAreShownByTheSupport() throws {
        let files = try RepositorySources.testFiles().filter { $0.path.hasPrefix("PrestoCVNextTests/") }
        let taking = try files.filter { try !Self.linesThatTakeTheKeyWindow(in: $0.text).isEmpty }
        #expect(taking.map(\.path) == [Self.support], "Show these windows with UIWindow.showForTheTest()")
    }

    @Test("The scan finds each call that makes a window key, and no comment or text", arguments: [
        ("window.rootViewController = host\nwindow.makeKeyAndVisible()", [2]),
        ("window.isHidden = false\nwindow.makeKey()", [2]),
        ("window\n    .makeKeyAndVisible()", [2]),
        ("window.showForTheTest()", []),
        ("// window.makeKeyAndVisible()\nlet text = \"window.makeKey()\"", []),
    ])
    func scanFindsTheCalls(source: String, lines: [Int]) throws {
        #expect(try Self.linesThatTakeTheKeyWindow(in: source) == lines)
    }

    /// The lines of a source, from 1, whose code makes a window key
    static func linesThatTakeTheKeyWindow(in source: String) throws -> [Int] {
        let call = try NSRegularExpression(pattern: #"\bmakeKey(?:AndVisible)?\b"#)
        return SwiftCode(source).skeleton.enumerated().compactMap { index, line in
            call.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) == nil ? nil : index + 1
        }
    }
}
