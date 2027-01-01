import Testing
import Foundation
import PrestoCVDomain
import PrestoCVApplication
@testable import PrestoCVPersistence
import PrestoCVCoreTestSupport

/// The samples the app ships, read from the repository: this file is PrestoCVCore/Tests/PrestoCVPersistenceTests/….
func bundledSamples() -> URL {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { root.deleteLastPathComponent() }
    return root.appendingPathComponent("PrestoCV/Resources/Samples", isDirectory: true)
}

/// The app's localizations other than English, which the samples at the top of the folder are written in.
let sampleLanguages = ["de", "es", "es-ES", "fr", "it", "pt", "pt-PT"]

func sampleFiles(in folder: URL) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".cv.json") }.sorted()
}

@Suite("DirectorySampleCVSource (#87)")
struct SampleSourceTests {
    @Test("the bundled samples decode through the store's strict decoder, each with the content a first run shows")
    func bundled() async throws {
        let samples = try await DirectorySampleCVSource(directory: bundledSamples()).samples()
        #expect(samples.count == 5)
        #expect(Set(samples.map(\.id)).count == 5)
        for cv in samples {
            #expect(cv.canBeSaved && !cv.title.isEmpty, "\(cv.title)")
            #expect(!cv.sections.experiences.isEmpty && !cv.sections.education.isEmpty && !cv.sections.skills.isEmpty, "\(cv.title)")
            #expect(cv.language?.tag == "en" && cv.personal.email != nil, "\(cv.title)")
        }
    }

    @Test("the examples are those of the app's language, English ones for a language that has none")
    func folderOfTheLanguage() async throws {
        let root = tempDir(); defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appendingPathComponent("pt-PT"), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: root.appendingPathComponent("fr"))
        func folder(_ localization: String?) -> String { DirectorySampleCVSource.folder(in: root, localization: localization).path }
        #expect(folder("pt-PT") == root.appendingPathComponent("pt-PT").path)
        for none in ["en", "ja", "fr", "", "..", nil] {
            #expect(folder(none) == root.path, "\(none ?? "nil")")
        }
    }

    @Test("every language the app speaks has the same five examples as English, written in that language", arguments: sampleLanguages)
    func everyLanguage(_ localization: String) async throws {
        let folder = DirectorySampleCVSource.folder(in: bundledSamples(), localization: localization)
        #expect(folder != bundledSamples(), "no folder for \(localization)")
        #expect(sampleFiles(in: folder) == sampleFiles(in: bundledSamples()))
        let samples = try await DirectorySampleCVSource(directory: folder).samples()
        #expect(samples.count == 5)
        for cv in samples {
            #expect(cv.canBeSaved && !cv.title.isEmpty && cv.title.count <= 75, "\(cv.title)")
            #expect(!cv.sections.experiences.isEmpty && !cv.sections.education.isEmpty && !cv.sections.skills.isEmpty, "\(cv.title)")
            #expect(cv.language?.tag == String(localization.prefix(2)) && cv.personal.email != nil, "\(cv.title)")
        }
    }

    @Test("no two examples of any language share an identifier")
    func identifiers() async throws {
        var ids: [CVID] = []
        for folder in [bundledSamples()] + sampleLanguages.map({ bundledSamples().appendingPathComponent($0) }) {
            ids += try await DirectorySampleCVSource(directory: folder).samples().map(\.id)
        }
        #expect(ids.count == 40 && Set(ids).count == ids.count)
    }

    @Test("a sample started on first run is saved into the store like any new CV")
    func startAndSave() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let use = StartFromSample(samples: DirectorySampleCVSource(directory: bundledSamples()), ids: SequentialIDGenerator())
        let sample = try #require(try await use.available().first)
        let started = use(sample)
        let saved = try await SaveCV(repository: repo(dir))(started)
        #expect(saved.revision == 1 && saved.id != sample.id && saved.sections == sample.sections)
        #expect(try await repo(dir).load(saved.id) == saved)
    }

    @Test("only .cv.json files are samples, in file-name order")
    func order() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(fileJSON(id: id2.raw.uuidString).utf8).write(to: dir.appendingPathComponent("b.cv.json"))
        try Data(fileJSON(id: id1.raw.uuidString).utf8).write(to: dir.appendingPathComponent("a.cv.json"))
        try Data("notes".utf8).write(to: dir.appendingPathComponent("README.txt"))
        #expect(try await DirectorySampleCVSource(directory: dir).samples().map(\.id) == [id1, id2])
    }

    @Test("a sample that cannot be used is an error, never skipped: the samples ship with the app")
    func broken() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(fileJSON().utf8).write(to: dir.appendingPathComponent("a.cv.json"))
        try Data("{".utf8).write(to: dir.appendingPathComponent("b.cv.json"))
        await #expect(throws: RepositoryError.corrupt(file: "b.cv.json")) { _ = try await DirectorySampleCVSource(directory: dir).samples() }
        try Data(fileJSON(version: 3).utf8).write(to: dir.appendingPathComponent("b.cv.json"))
        await #expect(throws: RepositoryError.upgradeRequired(file: "b.cv.json", version: 3)) { _ = try await DirectorySampleCVSource(directory: dir).samples() }
        await #expect(throws: RepositoryError.storeUnavailable(.cannotList)) {
            _ = try await DirectorySampleCVSource(directory: dir.appendingPathComponent("missing")).samples()
        }
    }
}
