import Foundation
import Testing

// MARK: - Info.plist Catalog Tests

/// The texts the system shows for the app, out of its Info.plist, read in the person's language (#167). The app's
/// target writes each purpose string, the reason the system gives when it asks the person for the camera, as an
/// `INFOPLIST_KEY_` build setting in English; `PrestoCVNext/Resources/InfoPlist.xcstrings` translates it. A purpose
/// string without the catalog's entry would ask for the camera in English in every language.
@Suite("Info.plist Catalog Tests")
struct InfoPlistCatalogTests {

    private static let projectFile = "PrestoCV.xcodeproj/project.xcproj"
    private static let catalogFile = "PrestoCVNext/Resources/InfoPlist.xcstrings"
    private static let prefix = "INFOPLIST_KEY_"

    /// The part of the project file that holds the targets' build settings.
    private struct Project: Decodable {
        struct Target: Decodable {
            let name: String
            let buildSettings: [String: Setting]?

            enum CodingKeys: String, CodingKey {
                case name
                case buildSettings = "build-settings"
            }
        }
        let targets: [Target]
    }

    /// A build setting's value: a text, or a list that the purpose strings never are.
    private enum Setting: Decodable {
        case text(String)
        case list

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            self = (try? container.decode(String.self)).map(Setting.text) ?? .list
        }
    }

    /// The purpose strings of the app's target, by their Info.plist key, as the target writes them in English.
    private static func purposeStrings() throws -> [String: String] {
        let data = try Data(contentsOf: Repository.root.appendingPathComponent(projectFile))
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        let project = try decoder.decode(Project.self, from: data)
        let app = try #require(project.targets.first { $0.name == "PrestoCV" }, "\(projectFile) has no PrestoCV target")
        var found: [String: String] = [:]
        for (setting, value) in app.buildSettings ?? [:] where setting.hasPrefix(prefix) {
            let key = String(setting.dropFirst(prefix.count))
            guard key.hasPrefix("NS"), key.hasSuffix("UsageDescription"), case .text(let text) = value else { continue }
            found[key] = text
        }
        return found
    }

    @Test("The app asks for the camera, the one device it uses, with a reason")
    func theCameraHasAPurposeString() throws {
        let purposes = try Self.purposeStrings()

        #expect(Set(purposes.keys) == ["NSCameraUsageDescription"], "\(purposes.keys.sorted())")
        #expect(!(purposes["NSCameraUsageDescription"] ?? "").isEmpty)
    }

    @Test("Each purpose string is in the catalog in each of the app's languages, in English as the target writes it")
    func eachPurposeStringIsTranslated() throws {
        let catalog = try LocalizationCatalog(contentsOf: Repository.root.appendingPathComponent(Self.catalogFile))
        let purposes = try Self.purposeStrings()

        #expect(Set(catalog.keys) == Set(purposes.keys), "\(Self.catalogFile) holds \(catalog.keys)")
        for (key, english) in purposes.sorted(by: { $0.key < $1.key }) {
            #expect(catalog.texts(of: key, in: "en") == [english], "\(key) differs from the target's setting")
            for language in LocalizationCatalog.languages where language != "en" {
                let texts = catalog.texts(of: key, in: language) ?? []
                #expect(texts.count == 1 && texts != [english], "\(key) is not translated into \(language): \(texts)")
                #expect(catalog.localization(of: key, in: language)?.state == "translated", "\(key) (\(language))")
            }
        }
    }
}
