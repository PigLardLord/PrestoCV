import Foundation
import Testing
@testable import ScreenWalkTools

/// The arguments of `screen-walk`: a wrong use prints the usage and exits with 2, before any file is read.
@Suite("The screen-walk command's arguments")
struct CommandTests {

    static let wrongUses: [[String]] = [
        [],
        ["walk"],
        ["compare"],
        ["compare", "before"],
        ["compare", "before", "after", "third"],
        ["compare", "before", "after", "--noise"],
        ["compare", "before", "after", "--out", "a", "--out", "b"],
        ["compare", "before", "after", "--colour"],
        ["index"],
        ["index", "a", "b"],
    ]

    @Test("A wrong use prints the usage on the error output and exits with 2", arguments: wrongUses)
    func wrongUse(_ arguments: [String]) {
        let result = ScreenWalkCommand.run(arguments)

        #expect(result.code == 2)
        #expect(result.output == [])
        #expect(result.errors.contains(ScreenWalkCommand.usage[0]))
    }

    @Test("--help prints the usage and exits with 0")
    func help() {
        let result = ScreenWalkCommand.run(["--help"])

        #expect(result.code == 0)
        #expect(result.output == ScreenWalkCommand.usage)
    }

    @Test("A folder that cannot be read stops compare with exit 2, naming it")
    func unreadableFolder() throws {
        try withFolder { folder in
            let missing = folder.appendingPathComponent("no-such-folder").path

            let result = ScreenWalkCommand.run(["compare", missing, folder.path])

            #expect(result.code == 2)
            #expect(result.errors.first?.contains(missing) == true)
        }
    }

    @Test("Options may come before the folders, as after them")
    func optionsFirst() throws {
        try withFolder { folder in
            let picture = PlantedPNG.file(Planted(width: 2, height: 2, fill: Pixel(1, 2, 3)))
            let before = try plant(["a.png": picture], in: folder, "before")
            let after = try plant(["a.png": picture], in: folder, "after")

            let result = ScreenWalkCommand.run(["compare", "--out", folder.appendingPathComponent("out").path, before.path, after.path])

            #expect(result.output == ["same 1"])
            #expect(result.code == 0)
        }
    }
}
