import Foundation

/// What a run of `screen-walk` printed and its exit code: 0 when nothing changed or is wrong, 1 when a picture changed,
/// is missing or is of the wrong appearance, 2 on a wrong use or a file it cannot read.
public struct CommandResult: Hashable, Sendable {
    public var code: Int32
    /// The lines for the standard output.
    public var output: [String]
    /// The lines for the standard error.
    public var errors: [String]
}

/// The command `screen-walk`: its arguments, its lines and its exit code. The executable only prints what it returns.
public enum ScreenWalkCommand {

    public static let usage = [
        "usage: screen-walk compare <before png folder> <after png folder> [--noise <png folder>] [--out <folder>]",
        "       screen-walk index <walk folder>",
    ]

    public static func run(_ arguments: [String]) -> CommandResult {
        guard let command = arguments.first else { return wrongUse("no command") }
        let rest = Array(arguments.dropFirst())
        switch command {
        case "--help", "-h", "help":
            return CommandResult(code: 0, output: usage, errors: [])
        case "compare":
            return compare(rest)
        case "index":
            guard rest.count == 1, let walk = rest.first, !walk.hasPrefix("-") else {
                return wrongUse("index takes one walk folder")
            }
            return finish { () throws(WalkFailure) in
                let report = try WalkIndex(walk: URL(fileURLWithPath: walk)).run()
                return (report.lines, report.failed)
            }
        default:
            return wrongUse("unknown command \(command)")
        }
    }

    // MARK: compare

    private static func compare(_ arguments: [String]) -> CommandResult {
        var folders: [String] = [], options: [String: String] = [:]
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            if argument == "--noise" || argument == "--out" {
                guard index + 1 < arguments.count else { return wrongUse("\(argument) takes a folder") }
                guard options[argument] == nil else { return wrongUse("\(argument) is given twice") }
                options[argument] = arguments[index + 1]
                index += 2
            } else if argument.hasPrefix("-") {
                return wrongUse("unknown option \(argument)")
            } else {
                folders.append(argument)
                index += 1
            }
        }
        guard folders.count == 2 else { return wrongUse("compare takes a before and an after folder") }
        let comparison = WalkComparison(
            before: URL(fileURLWithPath: folders[0]), after: URL(fileURLWithPath: folders[1]),
            noise: options["--noise"].map { URL(fileURLWithPath: $0) },
            out: options["--out"].map { URL(fileURLWithPath: $0) }
        )
        if let out = comparison.out {
            let inputs = [comparison.before, comparison.after] + (comparison.noise.map { [$0] } ?? [])
            guard !inputs.map(Folder.resolved).contains(Folder.resolved(out)) else {
                return wrongUse("--out must be a folder of its own: the diff pictures are PNG files too")
            }
        }
        return finish { () throws(WalkFailure) in
            let report = try comparison.run()
            return (report.lines, report.failed)
        }
    }

    // MARK: Results

    /// The result of a command that gives its lines and whether it failed, or stopped on a file.
    private static func finish(_ body: () throws(WalkFailure) -> (lines: [String], failed: Bool)) -> CommandResult {
        do {
            let (lines, failed) = try body()
            return CommandResult(code: failed ? 1 : 0, output: lines, errors: [])
        } catch {
            return CommandResult(code: 2, output: [], errors: ["screen-walk: \(error)"])
        }
    }

    private static func wrongUse(_ reason: String) -> CommandResult {
        CommandResult(code: 2, output: [], errors: ["screen-walk: \(reason)"] + usage)
    }
}
