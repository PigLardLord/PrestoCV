import Foundation
import Testing

/// A key of a string catalog is written once. A JSON reader keeps the last of two entries with one key and says
/// nothing, and so do the other checks of the catalog, which read it as JSON: a merge once left two copies of
/// `notice.tone.problem` and `notice.tone.warning` in the app's catalog (#702), and an edit of the first copy would
/// have shown nowhere. The check reads the text of each catalog, in the form Xcode writes it: one key of `strings` on a
/// line of its own, indented by four spaces.
@Suite("String catalogs - every key is written once")
struct CatalogDuplicateKeysTests {
    /// A key of `strings`, as Xcode writes it: four spaces, the key in quotes, a space, a colon and the opening brace.
    private static let keyLine = try! NSRegularExpression(pattern: #"^    "((?:[^"\\]|\\.)*)" : \{$"#)

    /// The keys of `text` written more than once, each once, in the order of their second copy.
    static func duplicateKeys(in text: String) -> [String] {
        var seen: Set<String> = []
        var repeated: [String] = []
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let line = String(line)
            guard let match = keyLine.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let range = Range(match.range(at: 1), in: line) else { continue }
            let key = String(line[range])
            if !seen.insert(key).inserted, !repeated.contains(key) {
                repeated.append(key)
            }
        }
        return repeated
    }

    private static func catalogs() throws -> [String] {
        try Repository.trackedFiles().filter { $0.hasSuffix(".xcstrings") }
    }

    @Test("a key written twice is found once, and keys of the entries inside a key are not read")
    func duplicatesAreFound() {
        let text = """
            {
              "sourceLanguage" : "en",
              "strings" : {
                "a.one" : {
                  "localizations" : {
                    "de" : {
                      "stringUnit" : {
                        "value" : "Eins"
                      }
                    }
                  }
                },
                "a.two" : {
                  "localizations" : {
                    "de" : {
                    }
                  }
                },
                "a.one" : {
                },
                "a \\"quoted\\" key" : {
                },
                "a.one" : {
                },
                "a \\"quoted\\" key" : {
                }
              },
              "version" : "1.0"
            }
            """

        #expect(Self.duplicateKeys(in: text) == ["a.one", "a \\\"quoted\\\" key"])
    }

    @Test("the check reads the app's catalog")
    func checkReadsTheCatalogs() throws {
        let catalogs = try Self.catalogs()
        let app = "PrestoCVNext/Resources/Localizable.xcstrings"

        #expect(catalogs.contains(app))
        let keys = try Repository.text(app).split(whereSeparator: \.isNewline).filter { $0.hasPrefix("    \"") }
        #expect(keys.count > 300, "Only \(keys.count) keys read in \(app)")
    }

    @Test("no catalog of the repository writes a key twice")
    func everyKeyIsWrittenOnce() throws {
        for path in try Self.catalogs() {
            let repeated = Self.duplicateKeys(in: try Repository.text(path))
            #expect(repeated.isEmpty, "\(path) writes these keys more than once; keep one entry of each: \(repeated)")
        }
    }
}
