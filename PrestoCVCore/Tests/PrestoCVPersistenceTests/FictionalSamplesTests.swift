import Testing
import Foundation

/// The example CVs the app offers describe invented people, so a reader can tell they are invented (#657): every web
/// address and e-mail is at a domain reserved for examples (RFC 2606), and every phone number reaches nobody.
@Suite("The bundled sample CVs are clearly fictional (#657)")
struct FictionalSamplesTests {
    private static let reserved = ["example.com", "example.org", "example.net"]

    private static func texts() throws -> [(file: String, text: String)] {
        let directory = bundledSamples()
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.hasSuffix(".cv.json") }.sorted()
        return try names.map { ($0, try String(contentsOf: directory.appendingPathComponent($0), encoding: .utf8)) }
    }

    private static func isReserved(_ host: String) -> Bool {
        let host = host.lowercased()
        return reserved.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func matches(_ pattern: String, in text: String) -> [[String]] {
        let regex = try! NSRegularExpression(pattern: pattern)
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).map { match in
            (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }

    @Test("every sample is found, and every web address and e-mail in it uses a reserved example domain")
    func reservedDomains() throws {
        let files = try Self.texts()
        #expect(files.count == 5)
        for (file, text) in files {
            for match in Self.matches(#"https?://([^/"\s:?#]+)"#, in: text) {
                #expect(Self.isReserved(match[1]), "\(file): the web address \(match[0]) is not at a reserved example domain")
            }
            for match in Self.matches(#"[A-Za-z0-9._%+-]+@([A-Za-z0-9.-]+)"#, in: text) {
                #expect(Self.isReserved(match[1]), "\(file): the e-mail \(match[0]) is not at a reserved example domain")
            }
            for match in Self.matches(#"\bwww\.[A-Za-z0-9.-]+"#, in: text) {
                #expect(Bool(false), "\(file): the bare address \(match[0]) names a real host")
            }
        }
    }

    /// Every string in a sample with the key it sits under, so a check reads the field it cares about whatever its place.
    private static func values(_ any: Any, key: String = "") -> [(key: String, value: String)] {
        if let text = any as? String { return [(key, text)] }
        if let list = any as? [Any] { return list.flatMap { values($0, key: key) } }
        if let object = any as? [String: Any] { return object.flatMap { values($1, key: $0) } }
        return []
    }

    private static func allValues() throws -> [(file: String, key: String, value: String)] {
        try texts().flatMap { file, text in
            let json = try JSONSerialization.jsonObject(with: Data(text.utf8))
            return values(json).filter { !["id", "createdAt", "updatedAt"].contains($0.key) }.map { (file, $0.key, $0.value) }
        }
    }

    private static func host(of address: String) -> String {
        var rest = Substring(address)
        if let scheme = rest.range(of: "://") { rest = rest[scheme.upperBound...] }
        return String(rest.prefix { !"/?#:".contains($0) })
    }

    @Test("every link, website and address field names a reserved example domain, with or without a scheme")
    func linkFieldsAreReserved() throws {
        for (file, key, value) in try Self.allValues() where ["link", "website", "url"].contains(where: key.lowercased().contains) {
            #expect(Self.isReserved(Self.host(of: value)), "\(file): the \(key) \(value) is not at a reserved example domain")
        }
    }

    @Test("every e-mail field holds an address at a reserved example domain")
    func emailFieldsAreReserved() throws {
        for (file, key, value) in try Self.allValues() where key.lowercased().contains("mail") {
            let parts = value.split(separator: "@", omittingEmptySubsequences: false)
            #expect(parts.count == 2 && Self.isReserved(String(parts[1])), "\(file): the \(key) \(value) is not an address at a reserved example domain")
        }
    }

    @Test("no text in any field holds a bare web address")
    func noBareAddresses() throws {
        let pattern = #"\b[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.(com|org|net|io|app|dev|edu|gov|co|info|us|uk|de|it|fr|es)\b"#
        for (file, key, value) in try Self.allValues() {
            for match in Self.matches(pattern, in: value) {
                #expect(Self.isReserved(match[0]), "\(file): the \(key) holds the address \(match[0]), which is not at a reserved example domain")
            }
        }
    }

    @Test("every phone-like number in any field is in the range kept for fiction: 555-0100 to 555-0199")
    func fictionPhones() throws {
        let pattern = #"(?:\+\d{1,3}\s?)?(?:\(\d{2,4}\)|\d{3})[\s.-]?\d{3}[\s.-]\d{4}"#
        var found = 0
        for (file, key, value) in try Self.allValues() {
            for match in Self.matches(pattern, in: value) {
                found += 1
                #expect(match[0].range(of: #"^\+1 \(\d{3}\) 555-01\d{2}$"#, options: .regularExpression) != nil,
                        "\(file): the \(key) holds the number \(match[0]), which can reach a real person")
            }
        }
        #expect(found == 5, "each sample has its own phone")
    }
}
