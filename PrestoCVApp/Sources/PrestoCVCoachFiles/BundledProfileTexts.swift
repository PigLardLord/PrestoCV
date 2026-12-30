import DiagnosticLogging
import Foundation
import PrestoCVDomain
import PrestoCVWorkflowPorts

/// The fixed texts of a composed profile that ship with the app (#993), one JSON file per language in the resource
/// folder `ProfileTexts`, named by its tag. A file that does not read is logged, and then there are no texts.
public struct BundledProfileTexts: ProfileTextsReading {
    private let root: URL
    private let logger: any DiagnosticLogger

    /// The texts of the app's own bundle.
    public init(logger: any DiagnosticLogger) {
        // The fallback is the path the folder would have: when the resource is missing, the lookup logs it.
        let root = Bundle.module.url(forResource: "ProfileTexts", withExtension: nil)
            ?? Bundle.module.bundleURL.appendingPathComponent("ProfileTexts")
        self.init(root: root, logger: logger)
    }

    /// The texts of a folder laid out the same way: the tests' fixtures.
    public init(root: URL, logger: any DiagnosticLogger) {
        self.root = root
        self.logger = logger
    }

    @concurrent public func texts(for tag: String) async -> ProfileTexts? {
        let language = tag.split(separator: "-").first.map(String.init) ?? tag
        do {
            for name in [tag, language] {
                guard let file = try Self.files(in: root)[name] else { continue }
                return try JSONDecoder().decode(ProfileTextsFile.self, from: Data(contentsOf: file)).texts
            }
        } catch {
            logger.error(.coach, "coach.profile.textsUnreadable")
        }
        return nil
    }

    /// The files by their tag. A tag is looked up among them, so none reaches another place on the disk.
    private static func files(in root: URL) throws -> [String: URL] {
        let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        return Dictionary(files.filter { $0.pathExtension == "json" }
            .map { ($0.deletingPathExtension().lastPathComponent, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

private struct ProfileTextsFile: Decodable {
    let oneYear: String
    let years: String
    let yearWords: Set<String>
    let ageBefore: Set<String>
    let ageAfter: Set<String>
    let qualities: [String: String]
    let and: String
    let goesOnAfter: Set<String>

    var texts: ProfileTexts {
        ProfileTexts(oneYear: oneYear, years: years, yearWords: yearWords, ageBefore: ageBefore, ageAfter: ageAfter,
                     qualities: qualities, and: and, goesOnAfter: goesOnAfter)
    }
}
