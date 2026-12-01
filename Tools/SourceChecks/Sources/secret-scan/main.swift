import Foundation
import SecretScan

// The directory the hook runs in: git starts hooks at the top of the worktree, and the index it names in
// GIT_INDEX_FILE may be a path relative to it.
let report = SecretScanCommand.report(
    arguments: Array(CommandLine.arguments.dropFirst()),
    in: URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
)
for line in report.lines {
    FileHandle.standardError.write(Data("\(line)\n".utf8))
}
exit(report.status)
