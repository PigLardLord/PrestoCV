import Foundation
import TradeCVCommand

let outcome = TradeCVCommand.run(Array(CommandLine.arguments.dropFirst())) { path in
    try Data(contentsOf: URL(fileURLWithPath: path))
}
FileHandle.standardOutput.write(Data(outcome.standardOutput.utf8))
FileHandle.standardError.write(Data(outcome.standardError.utf8))
exit(outcome.status)
