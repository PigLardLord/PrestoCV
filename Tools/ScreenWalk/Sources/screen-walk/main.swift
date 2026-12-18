import Foundation
import ScreenWalkTools

// The command's edge: it runs `ScreenWalkCommand` and prints its lines; the usage is at the top of Package.swift.
let result = ScreenWalkCommand.run(Array(CommandLine.arguments.dropFirst()))
for line in result.output { print(line) }
for line in result.errors { FileHandle.standardError.write(Data((line + "\n").utf8)) }
exit(result.code)
