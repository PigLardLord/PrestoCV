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
}
