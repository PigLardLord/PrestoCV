import Foundation
import PhraseBankEdge
import PhraseBankPublishing

let outcome = await PhraseBankCommand.run(Array(CommandLine.arguments.dropFirst()), edge: MachineEdge())
FileHandle.standardOutput.write(Data(outcome.standardOutput.utf8))
FileHandle.standardError.write(Data(outcome.standardError.utf8))
exit(outcome.status)
