import Foundation
import TradeCVCommand
import TradeCVEdge

let edge = Edge(
    files: LocalFiles(), model: HTTPModel(),
    environment: ProcessInfo.processInfo.environment.filter { $0.key == TradeCVCommand.secretsVariable }, now: Date())
let outcome = await TradeCVCommand.run(Array(CommandLine.arguments.dropFirst()), edge: edge)
FileHandle.standardOutput.write(Data(outcome.standardOutput.utf8))
FileHandle.standardError.write(Data(outcome.standardError.utf8))
exit(outcome.status)
