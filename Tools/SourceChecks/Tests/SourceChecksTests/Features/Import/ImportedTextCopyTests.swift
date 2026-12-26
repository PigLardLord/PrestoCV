import Testing

/// The text an import could not place is part of a CV: its copy stays on the device and leaves the clipboard by itself
/// (#832). The options of a clipboard's item cannot be read back from a test on the simulator, so the code is read.
@Suite("The copy of the imported text")
struct ImportedTextCopyTests {

    private func code(_ path: String) throws -> String {
        SwiftCode(try Repository.text(path)).skeleton.joined(separator: "\n")
    }

    @Test("The Copy button of the import's review asks for the copy that stays here")
    func reviewCopiesLocally() throws {
        let sheet = try code("PrestoCVNext/Features/Import/ImportReviewSheet.swift")

        #expect(sheet.contains("copyPersonalTextToPasteboard(review.notImported)"))
        #expect(!sheet.contains("copyToPasteboard("))
    }

    @Test("The review offers no selection, whose system Copy would leave the text on the shared clipboard")
    func reviewTextIsNotSelectable() throws {
        #expect(!(try code("PrestoCVNext/Features/Import/ImportReviewSheet.swift")).contains("textSelection"))
    }

    @Test("That copy is local and expires on iPhone and iPad, and stays on this Mac on a Mac")
    func copyIsLocalAndExpires() throws {
        let platform = try code("PrestoCVNext/Platform/Pasteboard.swift")

        #expect(platform.contains(".localOnly: true"))
        #expect(platform.contains(".expirationDate: Date(timeIntervalSinceNow: personalCopyLifetime)"))
        #expect(platform.contains("prepareForNewContents(with: .currentHostOnly)"))
        #expect(platform.contains("personalCopyLifetime: Double = 5 * 60\n"))
        // Nothing after the protected write puts the text on the clipboard once more without the protection
        let after = try #require(platform.components(separatedBy: "func copyPersonalTextToPasteboard").last)
        let copy = try #require(after.components(separatedBy: "@MainActor").first)
        #expect(!copy.contains("general.string ="))
        #expect(!copy.contains("clearContents"))
    }
}
