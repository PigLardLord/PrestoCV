import Foundation
import PhraseBankPublishing
import Testing

@Suite("Phrase bank tool - the command line")
struct CommandTests {
    /// Lines that are no use of the command.
    static let wrong: [[String]] = [
        [], ["sign"], ["--help"], ["build"],
        ["build", "--data", "/data"],
        ["build", "--data", "/data", "--generation", "0"],
        ["build", "--data", "/data", "--generation", "1", "--drop"],
        ["build", "--data", "/data", "--generation", "1", "--drop", "abc"],
        ["build", "--data", "/data", "--generation", "1", "--private-key", "/x"],
        ["build", "--data", "/data", "/other", "--generation", "1"],
        ["build", "--data", "/data", "--data", "/other", "--generation", "1"],
        ["build", "stray", "--data", "/data", "--generation", "1"],
        ["check", "--data", "/data", "--generation", "1"],
        ["report", "--data", "/data", "--generation", "1", "--out", "/r", "--sample", "-1"],
    ]

    @Test("A line that is no use of the command prints the usage and does nothing", arguments: wrong)
    func usage(_ arguments: [String]) async {
        let world = World()
        let outcome = await PhraseBankCommand.run(arguments, edge: world)
        #expect(outcome.status == 2 && outcome.standardError == PhraseBankCommand.usage)
        #expect(world.files(in: World.data).isEmpty)
    }

    @Test("A signed history is not read without the recovery key that checks it")
    func noRecoveryKey() async throws {
        let world = World()
        try world.expect(try await world.name(Phone()))
        let outcome = await PhraseBankCommand.run(["build", "--generation", "1", "--data", World.data], edge: world)
        #expect(outcome.standardError == "error: there are signed messages to check: give --recovery-key\n")
    }

    @Test("Control, bidirectional and invisible characters of a file are printed as their numbers")
    func printedCharacters() async {
        let world = World()
        let key = #"\u001b[2J\u202e\u200b\u3164\n"#
        world.write(Data("{\"schema\": 1, \"\(key)\": 1}".utf8), "/data/bank/it-IT.curated.json")
        let printed = await world.run("build").standardError
        #expect(printed.contains(#"\u{1B}[2J\u{202E}\u{200B}\u{3164}\u{A}"#), "\(printed.debugDescription)")
        #expect(printed.unicodeScalars.count { $0.value < 0x20 } == 1 && printed.hasSuffix("\n"))
    }

    @Test("A name of the site's folder is printed with its control characters as numbers too")
    func printedPaths() async throws {
        let world = World()
        world.write(Data(), "/site/a\u{1B}[2J")
        #expect(await world.run("monitor", "--folder", "/site").standardError
            == "error: bank/f1/r1/root/1.json: missing\n"
            + #"error: a\u{1B}[2J: there, and no signed message names it"# + "\n")
    }
}
