import Foundation
import Testing

// MARK: - Every notice names its tone

/// A notice says at a glance what kind of thing it tells (#702): its tone gives the tile at the head of its card and
/// the word VoiceOver reads first. `InlineNotice` takes the tone as an argument the call may leave out, so that the
/// notices of other tickets kept compiling while their screens waited; this check makes every call name it, `tone:`
/// among the arguments in its parentheses, even when the value is nil. A notice with nothing to tell of its kind names
/// its tone as nil, on purpose.
///
/// The check reads the code of the files, not their comments or the text of their strings (`SwiftCode`).
@Suite("Notices - every InlineNotice names its tone")
struct NoticeToneCallsTests {

    // MARK: - The rule

    private static let folder = "PrestoCVNext/"

    /// The start of a call of the notice: its name, then the parenthesis of its arguments.
    private static let call = try! NSRegularExpression(pattern: #"\bInlineNotice\s*\("#)

    /// The files whose notices do not name a tone yet, each with the issue that gives them one. The list only shrinks:
    /// an entry whose file names the tone of every notice fails (`pendingFilesStillNeedTheirEntry`).
    private static let pending: [String: Int] = [
        "PrestoCVNext/Features/Import/ImportReviewNotice.swift": 700,
        "PrestoCVNext/Features/Settings/SupportView.swift": 701,
        "PrestoCVNext/Features/Settings/TipJarView.swift": 701,
    ]

    /// The lines of `source`, counted from 1, where a call of `InlineNotice` starts whose arguments in parentheses hold
    /// no `tone:` of their own: one at depth zero, not the label of an argument of a call inside them.
    static func problems(in source: String) -> [Int] {
        let text = SwiftCode(source).skeleton.joined(separator: "\n")
        let whole = NSRange(text.startIndex..., in: text)
        return call.matches(in: text, range: whole).compactMap { match in
            guard let open = Range(match.range, in: text)?.upperBound else { return nil }
            let arguments = SwiftCode.split(SwiftCode.arguments(of: text, from: open))
            let namesTone = arguments.contains { argument in
                argument.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("tone:")
            }
            return namesTone ? nil : text[..<open].filter { $0 == "\n" }.count + 1
        }
    }

    private static func swiftFiles() throws -> [String] {
        try Repository.presentFiles().filter { $0.hasPrefix(folder) && $0.hasSuffix(".swift") }
    }

    // MARK: - Tests

    @Test("the check reads the notices of the new stack, so that a wrong folder does not pass it")
    func checkReadsTheNotices() throws {
        let calling = try Self.swiftFiles().filter { path in
            let text = try Repository.text(path)
            return Self.call.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
        }

        #expect(calling.count >= 8, "Only \(calling.count) files under \(Self.folder) call InlineNotice")
        #expect(calling.contains("PrestoCVNext/Features/CVList/CVListView.swift"))
    }

    @Test("a call with no tone is found, over one line or several, and a call that names one passes")
    func callsWithNoToneAreFound() {
        let source = """
            InlineNotice(actions: []) {
                WholeWordsText("support.mail.sent")
            }
            InlineNotice(tone: .problem, actions: []) { Text("a") }
            InlineNotice(
                actionTitle: "list.retry",
                emphasis: .preferred,
                action: reload
            ) { Text("b") }
            InlineNotice(actionTitle: "list.retry", emphasis: .preferred, tone: nil, action: reload) { Text("c") }
            InlineNotice (actions: actions(tone: .problem)) { Text("d") }
            // InlineNotice(actions: []) { Text("e") }
            Text("InlineNotice(actions: [])")
            InlineNotice(tone: status.noticeTone?.look,
                         actions: []) { Text("f") }
            """

        #expect(Self.problems(in: source) == [1, 5, 11])
    }

    @Test("every pending file still has a notice with no tone, so that an entry does not outlive its code")
    func pendingFilesStillNeedTheirEntry() throws {
        for path in Self.pending.keys.sorted() {
            #expect(!Self.problems(in: try Repository.text(path)).isEmpty,
                    "\(path) names the tone of every notice: remove its entry from `pending` in NoticeToneCallsTests")
        }
    }

    @Test("every notice of the new stack names its tone, but those of the pending files")
    func everyNoticeNamesItsTone() throws {
        var found: [String] = []
        for path in try Self.swiftFiles() where Self.pending[path] == nil {
            found += Self.problems(in: try Repository.text(path)).map { "\(path):\($0)" }
        }

        let message = "A notice names its tone (`tone:` in the call of InlineNotice), chosen by the view model that "
            + "raises it: \(found)"
        #expect(found.isEmpty, Comment(rawValue: message))
    }
}
