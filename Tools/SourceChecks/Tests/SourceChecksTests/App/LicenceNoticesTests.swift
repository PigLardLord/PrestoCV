import Foundation
import Testing

/// The notices file the app bundles for its Licences screen (#504) says what NOTICE and LICENSE say, so that the screen
/// never drifts from the files the repository publishes. The whitespace is compared normalised: the file joins a
/// paragraph's lines, LICENSE wraps and indents them.
@Suite("Licence notices")
struct LicenceNoticesTests {

    private static let path = "PrestoCVNext/Resources/Licences.json"

    private struct NoticesFile: Decodable {
        struct Licence: Decodable { let id: String, text: String }
        struct Notice: Decodable { let id: String, licence: String, thirdParty: Bool, text: String }
        let licences: [Licence]
        let notices: [Notice]
    }

    private static func file() throws -> NoticesFile {
        try #require(try Repository.trackedFiles().contains(path), "\(path) is not tracked")
        return try JSONDecoder().decode(NoticesFile.self, from: Data(try Repository.text(path).utf8))
    }

    private static func normalised(_ text: some StringProtocol) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    @Test("The app's own notice is the attribution of NOTICE, word for word")
    func ownNoticeIsTheAttribution() throws {
        let attribution = try Repository.text("NOTICE").split(separator: "\n", omittingEmptySubsequences: false)
            .drop { !$0.hasPrefix("    This product includes PrestoCV") }
            .prefix { $0.hasPrefix("    ") }
        let own = try Self.file().notices.filter { !$0.thirdParty }

        #expect(!attribution.isEmpty, "NOTICE has no attribution indented by four spaces")
        #expect(own.map { Self.normalised($0.text) } == [Self.normalised(attribution.joined(separator: " "))])
    }

    @Test("Every notice about the work of others is in NOTICE, word for word")
    func othersNoticesAreInNotice() throws {
        let notice = Self.normalised(try Repository.text("NOTICE"))
        let others = try Self.file().notices.filter(\.thirdParty)

        #expect(!others.isEmpty)
        for other in others {
            #expect(notice.contains(Self.normalised(other.text)), "\(other.text)")
        }
    }

    private struct BankFile: Decodable {
        struct Line: Decodable { let source: String }
        let lines: [Line]
    }

    /// The notice that credits a line's source: the bank's own word, an address of ESCO or a code of O*NET. Any other
    /// source stands for itself, and has no notice until one is written for it.
    private static func notice(of source: String) -> String {
        if source.hasPrefix("http://data.europa.eu/esco/") { return "esco" }
        if source.wholeMatch(of: /[0-9]{2}-[0-9]{4}\.[0-9]{2}/) != nil { return "onet" }
        return source
    }

    /// The page of the phrases shows the lines of every file of the bank the app bundles (#720): one whose source is
    /// not in the notices would be shown without the credit its licence asks for.
    @Test("Every source of the bundled phrase bank has its notice")
    func everySourceOfTheBankHasANotice() throws {
        let folder = "TradeCVs/Sources/TradeCVsBundled/Bank/"
        let files = try Repository.trackedFiles().filter { path in
            path.hasPrefix(folder) && (path.hasSuffix(".curated.json") || path.hasSuffix(".open.json"))
        }
        #expect(!files.isEmpty, "The scan no longer finds the bank: update it with the folder")
        let noticed = Set(try Self.file().notices.map(\.id))
        for path in files {
            let bank = try JSONDecoder().decode(BankFile.self, from: Data(try Repository.text(path).utf8))
            let sources = Set(bank.lines.map { Self.notice(of: $0.source) })
            #expect(!sources.isEmpty && sources.isSubset(of: noticed), "\(path): \(sources.subtracting(noticed))")
        }
    }

    @Test("The bundled Apache License is LICENSE, word for word")
    func apacheTextIsLicense() throws {
        let apache = try Self.file().licences.filter { $0.id == "Apache-2.0" }

        #expect(apache.map { Self.normalised($0.text) } == [Self.normalised(try Repository.text("LICENSE"))])
    }

    @Test("Every notice names a licence the file holds, and the file holds each licence once")
    func everyNoticeNamesAHeldLicence() throws {
        let file = try Self.file()
        let held = file.licences.map(\.id)

        #expect(Set(held).count == held.count, "a licence is in the file twice: \(held)")
        #expect(file.notices.filter { !held.contains($0.licence) }.map(\.licence) == [])
        #expect(!file.notices.isEmpty)
    }
}
