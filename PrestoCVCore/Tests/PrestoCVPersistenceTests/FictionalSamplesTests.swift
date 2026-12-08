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
            (0..<match.numberOfRanges).map { String(text[Range(match.range(at: $0), in: text)!]) }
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

    @Test("every phone number is in the range kept for fiction: 555-0100 to 555-0199")
    func fictionPhones() throws {
        for (file, text) in try Self.texts() {
            for match in Self.matches(#""phone":\s*"([^"]*)""#, in: text) {
                #expect(match[1].range(of: #"^\+1 \(\d{3}\) 555-01\d{2}$"#, options: .regularExpression) != nil,
                        "\(file): the phone \(match[1]) can reach a real person")
            }
        }
    }
}
