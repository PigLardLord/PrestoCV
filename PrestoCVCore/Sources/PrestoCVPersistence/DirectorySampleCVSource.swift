import Foundation
import PrestoCVDomain
import PrestoCVApplication

/// The sample CVs offered on first run, read from an injected directory: every `.cv.json` file, in file-name order,
/// in the stored format and through the store's own reader (R12). The samples ship with the app, so one that cannot
/// be used is an error, never skipped. Starting from a sample gives it a fresh identity (`StartFromSample`), so the
/// identifiers inside the files only need to differ from each other.
public struct DirectorySampleCVSource: SampleCVSource {
    let directory: URL, maxFileBytes: Int

    public init(directory: URL, maxFileBytes: Int = 5 * 1024 * 1024) {
        self.directory = directory; self.maxFileBytes = maxFileBytes
    }

    /// The folder of the samples for the app's localization: the folder of `root` with its name, or `root` itself, which
    /// holds the English ones.
    public static func folder(in root: URL, localization: String?) -> URL {
        guard let localization, !localization.isEmpty, localization.allSatisfy({ $0.isLetter || $0 == "-" }) else { return root }
        let folder = root.appendingPathComponent(localization, isDirectory: true)
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory)
        return exists && isDirectory.boolValue ? folder : root
    }

    public func samples() async throws(RepositoryError) -> [CV] {
        let names: [String]
        do { names = try FileManager.default.contentsOfDirectory(atPath: directory.path) } catch { throw .storeUnavailable(.cannotList) }
        var samples: [CV] = []
        for name in names.sorted() where name.hasSuffix(".cv.json") {
            switch StoredCVFile.read(directory.appendingPathComponent(name), maxBytes: maxFileBytes) {
            case .cv(let cv): samples.append(cv)
            case .absent, .unreadable: throw .unreadable(file: name)
            case .newer(let version): throw .upgradeRequired(file: name, version: version)
            case .corrupt: throw .corrupt(file: name)
            case .tooLarge: throw .tooLarge(file: name)
            }
        }
        return samples
    }
}
