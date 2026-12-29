import Foundation
import PhraseBankPublishing
import PhraseBankUpdates
import Testing

@Suite("Phrase bank tool - the report")
struct ReportTests {
    private let world = World()

    private func report(_ arguments: String...) async throws -> String {
        world.write(nil, "/report.md")
        try world.expect(await PhraseBankCommand.run(
            ["report", "--generation", "1", "--recovery-key", "/recovery.pub", "--data", World.data, "--out",
             "/report.md"] + arguments, edge: world))
        return String(decoding: try #require(world["/report.md"]), as: UTF8.self)
    }

    private func published() async throws {
        let phone = Phone()
        world.text(["l1": "Uno", "l2": "Due"])
        try world.expect(await world.run("build"))
        try world.expect(try await world.name(phone))
        try await world.publish(with: phone)
    }

    @Test("The first report counts the whole bank by origin")
    func first() async throws {
        world.text(["l1": "Uno", "l2": "Due"])
        try world.expect(await world.run("build"))
        let text = try await report()
        #expect(text.contains("The key in use has signed no manifest, so this is the whole bank."))
        #expect(text.contains("## it-IT curated: from nothing to revision 1"))
        #expect(text.contains("- lines added: 2 (written for the bank 2)"))
        #expect(text.contains("- trades added: 1 (cook)"))
    }

    @Test("A later report tells the lines added, changed and removed since the last signed manifest, with both wordings")
    func later() async throws {
        try await published()
        world.text(["l1": "Uno nuovo", "l3": "Tre"])
        try world.expect(await world.run("build"))
        let text = try await report()
        #expect(text.contains("Against the last signed manifest, epoch 1 version 1:"))
        #expect(text.contains("## it-IT curated: from revision 1 to revision 2"))
        for line in ["added", "changed", "removed"] {
            #expect(text.contains("- lines \(line): 1 (written for the bank 1)"))
        }
        #expect(text.contains("- `l1`, changed: Uno nuovo [duty, source prestocv]\n  - before: Uno [duty"))
        #expect(text.contains("- `l3`, added: Tre [duty, source prestocv]"))
        #expect(!text.contains("Due"))
    }

    @Test("With nothing changed the report says so")
    func nothing() async throws {
        try await published()
        #expect(try await report().contains("The list is the signed one."))
    }

    @Test("The panels' text stands in the report as given; without one the report says that none was given")
    func panels() async throws {
        world.text(["l1": "Uno"])
        try world.expect(await world.run("build"))
        let none = "**No panel's result was given for this report.**"
        #expect(try await report().contains(none))
        world.write(Data("Two panels passed it, 7 of 7.".utf8), "/panels.md")
        let text = try await report("--panels", "/panels.md")
        #expect(text.contains("Two panels passed it, 7 of 7."))
        #expect(!text.contains(none))
        #expect(text.contains("No person who hires has read these lines."))
    }

    @Test("The sample is of the size asked, the same at every run, and says of how many lines it is")
    func sample() async throws {
        world.text(["l1": "Uno", "l2": "Due", "l3": "Tre", "l4": "Quattro", "l5": "Cinque"])
        try world.expect(await world.run("build"))
        let two = try await report("--sample", "2")
        #expect(two.contains("A sample, 2 of the 5 lines added or changed:"))
        #expect(two.split(separator: "\n").count { $0.contains("`, added: ") } == 2)
        #expect(try await report("--sample", "2") == two)
        #expect(try await !report("--sample", "0").contains("A sample"))
    }

    @Test("Two lines of a trade with one wording are shown, and what the tool does not check is said")
    func checks() async throws {
        world.text(["l1": "Uno", "l2": "uno", "l3": "Tre"])
        try world.expect(await world.run("build"))
        let text = try await report()
        #expect(text.contains("**to look at:** 1 wordings"))
        #expect(text.contains("it-IT curated, cook: `l1` and `l2`: uno"))
        #expect(text.contains("**not checked by this tool:** a fact stated in a line"))
    }
}
