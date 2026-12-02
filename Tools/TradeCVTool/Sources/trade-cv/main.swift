import Foundation
import TradeCVCommand

/// The bytes of a file, at most one byte over the limit: a bigger file is never read whole, the command refuses it.
func readFile(_ path: String) throws -> Data {
    let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
    defer { try? handle.close() }
    return try handle.read(upToCount: TradeCVCommand.maximumFileBytes + 1) ?? Data()
}

let outcome = TradeCVCommand.run(Array(CommandLine.arguments.dropFirst()), reading: readFile)
FileHandle.standardOutput.write(Data(outcome.standardOutput.utf8))
FileHandle.standardError.write(Data(outcome.standardError.utf8))
exit(outcome.status)
