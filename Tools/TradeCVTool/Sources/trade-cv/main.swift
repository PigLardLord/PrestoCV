import Foundation
import TradeCVCommand
import TradeCVEdge
import TradeCVPage

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "page" {
    let outcome = PageCommand.run(Array(arguments.dropFirst()), reading: LocalFiles().read, listing: JSONFiles.list)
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

let edge = Edge(
    files: LocalFiles(), model: HTTPModel(),
    environment: ProcessInfo.processInfo.environment.filter { $0.key == TradeCVCommand.secretsVariable }, now: Date())
let outcome = await TradeCVCommand.run(arguments, edge: edge)
FileHandle.standardOutput.write(Data(outcome.standardOutput.utf8))
FileHandle.standardError.write(Data(outcome.standardError.utf8))
exit(outcome.status)
