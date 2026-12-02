import Foundation
import TradeCVCommand
import TradeCVPage

/// The bytes of a file, at most one byte over the limit: a bigger file is never read whole, the command refuses it.
func readFile(_ path: String) throws -> Data {
    let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
    defer { try? handle.close() }
    return try handle.read(upToCount: TradeCVCommand.maximumFileBytes + 1) ?? Data()
}

/// The paths of the `.json` files under a folder, at any depth.
func listJSONFiles(_ folder: String) throws -> [String] {
    var found: [String] = []
    for name in try FileManager.default.subpathsOfDirectory(atPath: folder) where name.hasSuffix(".json") {
        var isFolder: ObjCBool = false
        let path = folder + "/" + name
        if FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), !isFolder.boolValue { found.append(path) }
    }
    return found
}

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "page" {
    let outcome = PageCommand.run(Array(arguments.dropFirst()), reading: readFile, listing: listJSONFiles)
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
