import Foundation
import TradeCVCommand
import TradeCVPage

/// The bytes of a file, at most one byte over the limit: a bigger file is never read whole, the command refuses it.
func readFile(_ path: String) throws -> Data {
    let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
    defer { try? handle.close() }
    return try handle.read(upToCount: TradeCVCommand.maximumFileBytes + 1) ?? Data()
}

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "page" {
    let outcome = PageCommand.run(Array(arguments.dropFirst()), reading: readFile, listing: JSONFiles.list)
    if let page = outcome.page, let path = outcome.outputPath {
        do {
            try Data(page.utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
        } catch {
            FileHandle.standardError.write(Data("error: \(path): the page cannot be written: \(error)\n".utf8))
            exit(1)
        }
    }
    FileHandle.standardError.write(Data(outcome.standardError.utf8))
    exit(outcome.status)
}

let outcome = TradeCVCommand.run(arguments, reading: readFile)
FileHandle.standardOutput.write(Data(outcome.standardOutput.utf8))
FileHandle.standardError.write(Data(outcome.standardError.utf8))
exit(outcome.status)
