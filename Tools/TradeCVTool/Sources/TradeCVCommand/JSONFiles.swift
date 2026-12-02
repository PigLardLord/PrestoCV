import Foundation

/// The `.json` files of a folder for the commands that take a folder.
public enum JSONFiles {
    /// The paths of the regular `.json` files under a folder, at any depth. A symbolic link is never followed and never
    /// listed, so a link cannot lead the command to a file outside the folder.
    public static func list(in folder: String) throws -> [String] {
        let manager = FileManager.default
        var found: [String] = []
        for name in try manager.subpathsOfDirectory(atPath: folder) where name.hasSuffix(".json") {
            let path = folder + "/" + name
            if try manager.attributesOfItem(atPath: path)[.type] as? FileAttributeType == .typeRegular { found.append(path) }
        }
        return found
    }
}
