import Foundation

/// Why a command stopped before its verdict: a folder or file it could not read or write, a picture it does not read,
/// or a walk with no list of stops. Each names its path.
public enum WalkFailure: Error, Hashable, Sendable, CustomStringConvertible {
    case unreadableFolder(String)
    case unreadableFile(String)
    case unwritableFile(String)
    case picture(String, PNGFailure)
    /// A walk folder with no `stops-<device>.txt`.
    case noStopsList(String)
    /// A line of a stops list that is no stop's name.
    case notAStop(list: String, line: Int)

    public var description: String {
        switch self {
        case .unreadableFolder(let path): "\(path): cannot read the folder"
        case .unreadableFile(let path): "\(path): cannot read the file"
        case .unwritableFile(let path): "\(path): cannot write the file"
        case .picture(let path, let failure): "\(path): \(failure)"
        case .noStopsList(let path): "\(path): no stops-<device>.txt, the list of stops a walk writes"
        case .notAStop(let list, let line):
            "\(list), line \(line): not a stop's name (letters, digits, '.', '_' and '-', not starting with '.')"
        }
    }
}

/// The files of a walk's folders.
enum Folder {

    /// The names of the regular files in `folder` whose names end in `suffix`, sorted. A link is not followed.
    static func files(in folder: URL, endingIn suffix: String) throws(WalkFailure) -> [String] {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        } catch {
            throw .unreadableFolder(folder.path)
        }
        var files: [String] = []
        for name in names where name.hasSuffix(suffix) {
            let path = folder.appendingPathComponent(name).path
            let type: FileAttributeType?
            do {
                type = try FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType
            } catch {
                throw .unreadableFile(path)
            }
            if type == .typeRegular { files.append(name) }
        }
        return files.sorted()
    }

    static func read(_ file: URL) throws(WalkFailure) -> Data {
        do {
            return try Data(contentsOf: file)
        } catch {
            throw .unreadableFile(file.path)
        }
    }

    /// Writes `data` whole or not at all.
    static func write(_ data: Data, to file: URL) throws(WalkFailure) {
        do {
            try data.write(to: file, options: .atomic)
        } catch {
            throw .unwritableFile(file.path)
        }
    }

    /// The folder's path with `.` and `..` resolved, and links: two paths of one folder give one path.
    static func resolved(_ folder: URL) -> String {
        folder.standardizedFileURL.resolvingSymlinksInPath().path
    }
}
