import Foundation
import Testing

// MARK: - Archive Trade Forms Script Tests

/// `Tools/Release/check-archive-trade-forms.sh` holds the trade forms and the phrase bank's files an archive ships to
/// the sources', byte for byte (#873, ADR 0048). The tests of `TradeCVs`, which the archive step runs too, hold the
/// sources' files to the `approved.json` of their folder: together they keep a file the owner did not approve out of a
/// release. These tests run a copy of
/// the script in a folder of its own, laid out as the repository, with a fixture archive beside it.
@Suite("check-archive-trade-forms.sh")
struct ArchiveTradeFormsScriptTests {

    /// Where the forms sit in the sources, and where Xcode puts the resource folder of `TradeCVsBundled` in an iOS app.
    static let sources = "TradeCVs/Sources/TradeCVsBundled/Forms"
    static let bundled = "Products/Applications/PrestoCV.app/TradeCVs_TradeCVsBundled.bundle/Forms"

    static let readme = "# Bundled trade forms\n"
    static let list = #"{"approved": [{"market": "it-IT", "trade": "cook", "sha256": "abc", "date": "2026-12-20"}]}"#
    static let cook = #"{"trade": "cook", "market": "it-IT"}"# + "\n"
    static let baker = #"{"trade": "baker", "market": "it-IT"}"# + "\n"

    /// The folder of a release with one approved form, as the sources hold it.
    static let oneForm = ["README.md": readme, "approved.json": list, "it-IT/cook.json": cook]
    /// The folder before any form is approved: the list and the README only.
    static let noForm = ["README.md": readme, "approved.json": #"{"approved": []}"#]

    // MARK: Passing

    @Test("An archive whose forms are the sources' passes")
    func sameFormsPass() throws {
        let run = try Self.run(sources: Self.oneForm, archive: [Self.bundled: Self.oneForm])

        #expect(run.status == 0, Comment(rawValue: run.output))
        let passed = "\(Self.bundled) holds the sources' 3 files, byte for byte:"
            + " checks of the trade forms passed"
        #expect(run.lines.contains(passed), Comment(rawValue: run.output))
    }

    @Test("Before any form is approved, an archive with the list and the README only passes")
    func noFormYetPasses() throws {
        let run = try Self.run(sources: Self.noForm, archive: [Self.bundled: Self.noForm])

        #expect(run.status == 0, Comment(rawValue: run.output))
    }

    @Test("Finder's .DS_Store in the sources, which Xcode does not copy, is no difference")
    func finderFileIsNoDifference() throws {
        var sources = Self.oneForm
        sources[".DS_Store"] = "finder"
        sources["it-IT/.DS_Store"] = "finder"
        let run = try Self.run(sources: sources, archive: [Self.bundled: Self.oneForm])

        #expect(run.status == 0, Comment(rawValue: run.output))
    }

    // MARK: Failing

    @Test("A form changed in the archive, even by one byte, fails and is named")
    func changedFormFails() throws {
        var archived = Self.oneForm
        archived["it-IT/cook.json"] = Self.cook + "\n"
        let run = try Self.run(sources: Self.oneForm, archive: [Self.bundled: archived])

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == ["the archive's it-IT/cook.json is not the sources', byte for byte"])
    }

    @Test("A form in the archive that the sources do not hold, so no approval covers it, fails and is named")
    func unlistedFormFails() throws {
        var archived = Self.oneForm
        archived["it-IT/baker.json"] = Self.baker
        let run = try Self.run(sources: Self.oneForm, archive: [Self.bundled: archived])

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == ["the archive holds it-IT/baker.json, which the sources do not"])
    }

    @Test("A form the sources hold and the archive lacks fails and is named")
    func missingFormFails() throws {
        var archived = Self.oneForm
        archived["it-IT/cook.json"] = nil
        let run = try Self.run(sources: Self.oneForm, archive: [Self.bundled: archived])

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == ["the archive lacks it-IT/cook.json, which the sources hold"])
    }

    @Test("An approved list in the archive that is not the sources' fails")
    func changedListFails() throws {
        var archived = Self.oneForm
        archived["approved.json"] = #"{"approved": []}"#
        let run = try Self.run(sources: Self.oneForm, archive: [Self.bundled: archived])

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == ["the archive's approved.json is not the sources', byte for byte"])
    }

    @Test("Every difference is named, not only the first")
    func everyDifferenceIsNamed() throws {
        var archived = Self.oneForm
        archived["it-IT/cook.json"] = Self.baker
        archived["fr-FR/baker.json"] = Self.baker
        let run = try Self.run(sources: Self.oneForm, archive: [Self.bundled: archived])

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == [
            "the archive holds fr-FR/baker.json, which the sources do not",
            "the archive's it-IT/cook.json is not the sources', byte for byte",
        ])
    }

    @Test("The folder is found by its approved list, whatever the bundle that holds it is named")
    func folderFoundByItsList() throws {
        var archived = Self.oneForm
        archived["it-IT/baker.json"] = Self.baker
        let renamed = "Products/Applications/PrestoCV.app/Renamed.bundle/Forms"
        let run = try Self.run(sources: Self.oneForm, archive: [renamed: archived])

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == ["the archive holds it-IT/baker.json, which the sources do not"])
    }

    @Test("An archive with no folder of trade forms fails, also while the sources hold no form")
    func noFolderFails() throws {
        for sources in [Self.oneForm, Self.noForm] {
            let run = try Self.run(sources: sources, archive: [:])

            #expect(run.status == 1, Comment(rawValue: run.output))
            #expect(run.errors == ["the archive holds no folder of trade forms with its approved.json"])
        }
    }

    @Test("A folder of trade forms without its list, or that is a link, fails: the app would read its forms unchecked")
    func folderWithoutItsListFails() throws {
        let unlisted = ["README.md": Self.readme, "it-IT/cook.json": Self.cook]
        let withoutList = try Self.run(sources: Self.noForm, archive: [Self.bundled: unlisted])
        #expect(withoutList.status == 1, Comment(rawValue: withoutList.output))
        #expect(withoutList.errors == ["the archive holds no folder of trade forms with its approved.json"])

        let linked = try Self.run(sources: Self.noForm, archive: ["elsewhere": unlisted]) { archive in
            let folder = archive.appendingPathComponent(Self.bundled)
            try FileManager.default.createDirectory(
                at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(
                at: folder, withDestinationURL: archive.appendingPathComponent("elsewhere"))
        }
        #expect(linked.status == 1, Comment(rawValue: linked.output))
        #expect(linked.errors == ["the archive holds no folder of trade forms with its approved.json"])
    }

    @Test("Two folders of trade forms in the archive fail")
    func twoFoldersFail() throws {
        let other = "Products/Applications/PrestoCV.app/Other.bundle/Forms"
        let run = try Self.run(sources: Self.oneForm, archive: [Self.bundled: Self.oneForm, other: Self.oneForm])

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == ["the archive holds more than one folder of trade forms: \(other) \(Self.bundled)"])
    }

    @Test("A link in the archive's folder of trade forms fails, even to a file with the right bytes")
    func linkFails() throws {
        var archived = Self.oneForm
        archived["it-IT/cook.json"] = nil
        let run = try Self.run(sources: Self.oneForm, archive: [Self.bundled: archived]) { archive in
            let form = archive.appendingPathComponent(Self.bundled).appendingPathComponent("it-IT/cook.json")
            let target = archive.appendingPathComponent("cook.json")
            try Self.cook.write(to: target, atomically: true, encoding: .utf8)
            let market = form.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: market, withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(at: form, withDestinationURL: target)
        }

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == [
            "the archive's folder of trade forms holds it-IT/cook.json, which is not a regular file or a folder",
            "the archive lacks it-IT/cook.json, which the sources hold",
        ])
    }

    @Test("An archive with no app fails")
    func noAppFails() throws {
        let run = try Self.run(sources: Self.oneForm, archive: [:], withApp: false)

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == ["no PrestoCV.app in ARCHIVE"])
    }

    @Test("Sources with no approved list fail")
    func noListFails() throws {
        var sources = Self.oneForm
        sources["approved.json"] = nil
        let run = try Self.run(sources: sources, archive: [Self.bundled: Self.oneForm])

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == ["no approved list at \(Self.sources)/approved.json"])
    }

    // MARK: The phrase bank

    static let bankSources = "TradeCVs/Sources/TradeCVsBundled/Bank"
    static let bankBundled = "Products/Applications/PrestoCV.app/TradeCVs_TradeCVsBundled.bundle/Bank"
    static let noBank = ["README.md": "# Bank\n", "approved.json": #"{"approved": []}"#]
    static let oneBank = [
        "README.md": "# Bank\n", "approved.json": #"{"approved": [1]}"#, "it-IT.curated.json": "{}\n",
    ]

    @Test("An archive whose files of the phrase bank are the sources' passes, beside its forms")
    func sameBankPasses() throws {
        let run = try Self.run(
            sources: Self.oneForm, bank: Self.oneBank,
            archive: [Self.bundled: Self.oneForm, Self.bankBundled: Self.oneBank])

        #expect(run.status == 0, Comment(rawValue: run.output))
        let passed = "\(Self.bankBundled) holds the sources' 3 files, byte for byte:"
            + " checks of the phrase bank files passed"
        #expect(run.lines.contains(passed), Comment(rawValue: run.output))
    }

    @Test("A file of the phrase bank changed, added or missing in the archive fails and is named, and so is a form")
    func changedBankFails() throws {
        let archived = ["README.md": "# Bank\n", "approved.json": "{}", "fr-FR.curated.json": "{}\n"]
        var forms = Self.oneForm
        forms["it-IT/cook.json"] = Self.baker
        let run = try Self.run(
            sources: Self.oneForm, bank: Self.oneBank,
            archive: [Self.bundled: forms, Self.bankBundled: archived])

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == [
            "the archive's it-IT/cook.json is not the sources', byte for byte",
            "the archive's approved.json is not the sources', byte for byte",
            "the archive holds fr-FR.curated.json, which the sources do not",
            "the archive lacks it-IT.curated.json, which the sources hold",
        ])
    }

    @Test("A file of the phrase bank in the sources fails when the archive holds no folder of them, or two")
    func bankFolderCount() throws {
        let none = try Self.run(
            sources: Self.oneForm, bank: Self.oneBank, archive: [Self.bundled: Self.oneForm])
        #expect(none.status == 1, Comment(rawValue: none.output))
        #expect(none.errors == ["the archive holds no folder of phrase bank files with its approved.json"])

        let other = "Products/Applications/PrestoCV.app/Other.bundle/Bank"
        let two = try Self.run(
            sources: Self.oneForm, bank: Self.oneBank,
            archive: [Self.bundled: Self.oneForm, Self.bankBundled: Self.oneBank, other: Self.oneBank])
        #expect(two.status == 1, Comment(rawValue: two.output))
        #expect(two.errors == [
            "the archive holds more than one folder of phrase bank files: \(other) \(Self.bankBundled)"
        ])
    }

    @Test("An approved list in a folder of another name fails: its files are checked against nothing")
    func unknownFolderFails() throws {
        let other = "Products/Applications/PrestoCV.app/TradeCVs_TradeCVsBundled.bundle/Drafts"
        let run = try Self.run(
            sources: Self.oneForm, archive: [Self.bundled: Self.oneForm, other: Self.oneForm])

        #expect(run.status == 1, Comment(rawValue: run.output))
        #expect(run.errors == ["the archive holds \(other)/approved.json, in no folder this check knows"])
    }

    // MARK: Running the script

    struct Run {
        let status: Int32
        let output: String

        var lines: [String] { output.components(separatedBy: "\n") }
        /// What the `::error::` lines say, in their order.
        var errors: [String] {
            lines.compactMap { $0.hasPrefix("::error::") ? String($0.dropFirst("::error::".count)) : nil }
        }
    }

    /// Runs a copy of the script in a folder laid out as the repository: the sources' folder of forms holds `sources`
    /// (relative path to text) and that of the phrase bank `bank`, and the archive `ARCHIVE` beside it holds each
    /// folder of `archive` (path in the archive to its files). `prepare` gets the archive's folder to change it further
    /// before the run.
    static func run(
        sources: [String: String],
        bank: [String: String]? = nil,
        archive: [String: [String: String]],
        withApp: Bool = true,
        prepare: ((URL) throws -> Void)? = nil
    ) throws -> Run {
        let fileManager = FileManager.default
        let folder = fileManager.temporaryDirectory.appendingPathComponent("trade-forms-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: folder) }
        let script = folder.appendingPathComponent("Tools/Release/check-archive-trade-forms.sh")
        try fileManager.createDirectory(at: script.deletingLastPathComponent(), withIntermediateDirectories: true)
        let original = Repository.root.appendingPathComponent("Tools/Release/check-archive-trade-forms.sh")
        try fileManager.copyItem(at: original, to: script)
        try write(sources, under: folder.appendingPathComponent(Self.sources))
        try write(bank ?? Self.noBank, under: folder.appendingPathComponent(Self.bankSources))

        let archiveFolder = folder.appendingPathComponent("ARCHIVE")
        if withApp {
            let app = archiveFolder.appendingPathComponent("Products/Applications/PrestoCV.app")
            try fileManager.createDirectory(at: app, withIntermediateDirectories: true)
        }
        // A test that says nothing of the phrase bank gets the same folder on both sides
        if bank == nil, withApp {
            try write(Self.noBank, under: archiveFolder.appendingPathComponent(Self.bankBundled))
        }
        for (path, files) in archive {
            try write(files, under: archiveFolder.appendingPathComponent(path))
        }
        try prepare?(archiveFolder)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["bash", script.path, "ARCHIVE"]
        process.currentDirectoryURL = folder
        process.environment = ["PATH": "/usr/bin:/bin", "LC_ALL": "C", "TMPDIR": folder.path]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Run(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }

    /// Writes each file of `files` (relative path to text) under `folder`, with the folders it needs.
    static func write(_ files: [String: String], under folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (path, text) in files {
            let file = folder.appendingPathComponent(path)
            let parent = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
    }
}
