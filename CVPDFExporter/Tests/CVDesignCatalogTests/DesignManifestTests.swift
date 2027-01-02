import Testing
import Foundation
import CVDesignCatalog

private func violations(of data: Data) -> [DesignPackageViolation]? {
    do throws(DesignPackageRejected) { _ = try DesignPackageValidator().validate(data); return nil } catch { return error.violations }
}

private func fragment(_ json: String) throws -> Any {
    try JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed)
}

private func version(_ text: String) throws -> DesignVersion {
    try #require(DesignVersion(text), "\(text) should be a version")
}

/// Texts that are not versions, built step by step: a long literal array is slow to type-check.
private let invalidVersions: [String] = {
    var texts: [String] = []
    texts.append(contentsOf: ["", "1", "1.0", "1.0.0.0", "1..0", "1.0.", ".1.0"])
    texts.append(contentsOf: ["01.0.0", "1.00.0", "1.0.00", "+1.0.0", "-1.0.0", "1.-1.0"])
    texts.append(contentsOf: ["1.0.0-beta", "1.0.0+build", "v1.0.0", "1.0.x", "1,0,0"])
    texts.append(contentsOf: [" 1.0.0", "1.0.0 ", "1. 0.0", "1.0.0\n", "1.0.0\u{2028}"])
    texts.append(contentsOf: ["9999999999.0.0", "1.9999999999.0", "1.0.9999999999", "\u{0661}.0.0"])
    return texts
}()

private let orderedPairs: [(greater: String, lesser: String)] = {
    var pairs: [(greater: String, lesser: String)] = []
    pairs.append(("1.0.10", "1.0.9"))
    pairs.append(("1.10.0", "1.9.9"))
    pairs.append(("2.0.0", "1.99.99"))
    pairs.append(("10.0.0", "9.0.0"))
    pairs.append(("1.0.1", "1.0.0"))
    pairs.append(("1.1.0", "1.0.99"))
    pairs.append(("0.0.1", "0.0.0"))
    return pairs
}()

@Suite("the manifest names a design's defaults and an ordered version (#125)")
struct DesignManifestTests {
    // MARK: Default palette and font scheme

    @Test("a package with valid defaults decodes them", arguments: NamedPalette.allCases, FontScheme.allCases)
    func defaults(palette: NamedPalette, fonts: FontScheme) throws {
        let data = designData(".cv{}", manifestExtra: ["defaultPalette": palette.rawValue, "defaultFonts": fonts.rawValue])
        let design = try DesignPackageValidator().validate(data)
        #expect(design.manifest.defaultPalette == palette && design.manifest.defaultFonts == fonts)
    }

    @Test("a missing default is a malformed manifest, not an unknown identifier", arguments: ["defaultPalette", "defaultFonts"])
    func missingDefault(key: String) {
        #expect(violations(of: designData(".cv{}", manifestWithout: [key])) == [.malformed("manifest")])
    }

    @Test("a default that is not a string is a malformed manifest", arguments: [
        ("defaultPalette", "3"), ("defaultFonts", "null"), ("defaultPalette", #"["ink"]"#), ("defaultFonts", "true"),
    ])
    func defaultNotAString(key: String, json: String) throws {
        #expect(violations(of: designData(".cv{}", manifestExtra: [key: try fragment(json)])) == [.malformed("manifest")])
    }

    @Test("an unknown palette is reported by its identifier", arguments: ["", "minimal", "Ink", "ink ", "ink\n", "../ink"])
    func unknownPalette(identifier: String) {
        #expect(violations(of: designData(".cv{}", manifestExtra: ["defaultPalette": identifier])) == [.unknownPalette(identifier)])
    }

    @Test("an unknown font scheme is reported by its identifier", arguments: ["", "comic", "Serif", "serif ", "serif\n", "Georgia"])
    func unknownFonts(identifier: String) {
        #expect(violations(of: designData(".cv{}", manifestExtra: ["defaultFonts": identifier])) == [.unknownFontScheme(identifier)])
    }

    @Test("the violations of one package add up")
    func violationsAdd() {
        let data = designData(".cv{}", id: "Bad", manifestExtra: ["version": "1", "defaultPalette": "x", "defaultFonts": "y"])
        #expect(violations(of: data) == [.invalidID("Bad"), .invalidVersion("1"), .unknownPalette("x"), .unknownFontScheme("y")])
    }

    @Test("the violations name what was wrong, quoted")
    func descriptions() {
        #expect(DesignPackageViolation.unknownPalette("minimal").description == #"unknown palette "minimal""#)
        #expect(DesignPackageViolation.unknownFontScheme("comic").description == #"unknown font scheme "comic""#)
        #expect(DesignPackageViolation.invalidVersion("1.0").description == #"invalid version "1.0""#)
        #expect(DesignPackageViolation.invalidID("Bad").description == #"invalid id "Bad""#)
        #expect(DesignPackageViolation.unknownKeys(["scripts"]).description == #"unknown keys (1): "scripts""#)
    }

    // MARK: Entry head (#644)

    @Test("a manifest that names no entry head has the stacked one, in the manifest and in the stylesheet")
    func noEntryHead() throws {
        let design = try DesignPackageValidator().validate(designData(".cv{}"))
        #expect(design.manifest.forms.entryHead == .stacked && design.stylesheet.forms.entryHead == .stacked)
    }

    @Test("a manifest's entry head reaches the manifest and the stylesheet, which never part", arguments: EntryHead.allCases)
    func entryHead(form: EntryHead) throws {
        let design = try DesignPackageValidator().validate(designData(".cv{}", manifestExtra: ["entryHead": form.rawValue]))
        #expect(design.manifest.forms.entryHead == form && design.stylesheet.forms.entryHead == form)
    }

    @Test("an unknown entry head is reported by its name",
          arguments: ["", "twolines", "TwoLines", "twoLines ", "inline", "sidebar"])
    func unknownEntryHead(form: String) {
        #expect(violations(of: designData(".cv{}", manifestExtra: ["entryHead": form])) == [.unknownForm("entryHead", form)])
        #expect(DesignPackageViolation.unknownForm("entryHead", "inline").description == #"unknown entryHead "inline""#)
    }

    @Test("an entry head that is not a string is a malformed manifest", arguments: ["2", "null", #"["twoLines"]"#, "true"])
    func entryHeadNotAString(json: String) throws {
        let data = designData(".cv{}", manifestExtra: ["entryHead": try fragment(json)])
        #expect(violations(of: data) == [.malformed("manifest")])
    }

    /// A store writes the manifest back into the package it keeps: the stacked head is written as no key, so a design
    /// stored before the key existed reads and writes as it did, and the two-line head survives the round trip.
    @Test("the manifest writes the stacked head as no key and reads a missing key as stacked; another head round-trips")
    func entryHeadCoding() throws {
        let stacked = DesignManifest(id: "a", name: "A", version: try version("1.0.0"), description: "",
                                     defaultPalette: .ink, defaultFonts: .system)
        let written = try JSONSerialization.jsonObject(with: JSONEncoder().encode(stacked)) as? [String: Any]
        #expect(written?["entryHead"] == nil && written?.count == 7)
        #expect(try JSONDecoder().decode(DesignManifest.self, from: JSONEncoder().encode(stacked)) == stacked)
        var twoLines = stacked
        twoLines.forms.entryHead = .twoLines
        let data = try JSONEncoder().encode(twoLines)
        #expect((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["entryHead"] as? String == "twoLines")
        #expect(try JSONDecoder().decode(DesignManifest.self, from: data) == twoLines)
    }

    // MARK: The layout (#469)

    @Test("a manifest's layout and side sections reach the manifest and the stylesheet, and one that names none has one column",
          arguments: [
              (nil, nil, .single), ("single", nil, .single), ("sideColumn", [], .sideColumn([])),
              ("sideColumn", ["languages", "skills"], .sideColumn([.skills, .languages])),
              ("sideColumn", ["interests", "profiles", "certifications", "languages", "skills"], .sideColumn(Set(SideSection.allCases))),
          ] as [(String?, [String]?, PageLayout)])
    func layout(name: String?, kinds: [String]?, layout: PageLayout) throws {
        var keys: [String: Any] = [:]
        keys["layout"] = name; keys["sideSections"] = kinds
        let design = try DesignPackageValidator().validate(designData(".cv{}", manifestExtra: keys))
        #expect(design.manifest.forms.layout == layout && design.stylesheet.forms.layout == layout)
    }

    @Test("an unknown layout is reported by its name, and one that is not a string is a malformed manifest")
    func unknownLayout() throws {
        for layout in ["", "sidecolumn", "sideColumn ", "sidebar", "twoLines"] {
            #expect(violations(of: designData(".cv{}", manifestExtra: ["layout": layout])) == [.unknownForm("layout", layout)])
        }
        for json in ["2", "null", #"["sideColumn"]"#, "true"] {
            let data = designData(".cv{}", manifestExtra: ["layout": try fragment(json)])
            #expect(violations(of: data) == [.malformed("manifest")], "\(json)")
        }
    }

    @Test("the side sections are kinds a narrow column can hold, each named once, and come with the side column alone", arguments: [
        ("sideColumn", ["skills", "hobbies"], .unknownSideSection("hobbies")), ("sideColumn", ["Skills"], .unknownSideSection("Skills")),
        ("sideColumn", ["summary"], .unknownSideSection("summary")), ("sideColumn", ["experience"], .unknownSideSection("experience")),
        ("sideColumn", ["education"], .unknownSideSection("education")), ("sideColumn", ["contacts"], .unknownSideSection("contacts")),
        ("sideColumn", ["skills", "languages", "skills"], .repeatedSideSection("skills")),
        ("sideColumn", nil, .noSideSections), ("single", [], .sideSectionsWithoutSideColumn), (nil, ["skills"], .sideSectionsWithoutSideColumn),
    ] as [(String?, [String]?, DesignPackageViolation)])
    func sideSections(layout: String?, kinds: [String]?, violation: DesignPackageViolation) throws {
        var keys: [String: Any] = [:]
        keys["layout"] = layout; keys["sideSections"] = kinds
        #expect(violations(of: designData(".cv{}", manifestExtra: keys)) == [violation])
        var manifest = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Self.manifest(.single))) as? [String: Any])
        manifest.merge(keys) { $1 }
        let stored = try JSONSerialization.data(withJSONObject: manifest)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(DesignManifest.self, from: stored) }
    }

    @Test("side sections that are no list of strings make a malformed manifest, and a refusal says why")
    func malformedSideSections() throws {
        for json in ["null", #""skills""#, "[1]", "[null]", #"{"skills":true}"#] {
            let data = designData(".cv{}", manifestExtra: ["layout": "sideColumn", "sideSections": try fragment(json)])
            #expect(violations(of: data) == [.malformed("manifest")], "\(json)")
        }
        #expect(DesignPackageViolation.unknownSideSection("hobbies").description == #"unknown side section "hobbies""#)
        #expect(DesignPackageViolation.unknownSideSection("experience").description
            == #"a section too long for the side column: "experience""#)
    }

    private static func manifest(_ layout: PageLayout) throws -> DesignManifest {
        var manifest = DesignManifest(id: "a", name: "A", version: try #require(DesignVersion("1.0.0")), description: "",
                                      defaultPalette: .ink, defaultFonts: .system)
        manifest.forms.layout = layout
        return manifest
    }

    @Test("the manifest writes one column as no key; a side column round-trips with its sections")
    func layoutCoding() throws {
        func written(_ layout: PageLayout) throws -> [String: Any] {
            try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Self.manifest(layout))) as? [String: Any])
        }
        #expect(try written(.single).keys.filter { ["layout", "sideSections"].contains($0) }.isEmpty)
        for kinds: Set<SideSection> in [[], [.interests, .skills]] {
            let keys = try written(.sideColumn(kinds)), manifest = try Self.manifest(.sideColumn(kinds))
            #expect(keys["layout"] as? String == "sideColumn")
            #expect(keys["sideSections"] as? [String] == (kinds.isEmpty ? [] : ["skills", "interests"]))
            #expect(try JSONDecoder().decode(DesignManifest.self, from: JSONEncoder().encode(manifest)) == manifest)
        }
    }

    // MARK: Violations do not echo a package at length

    private static func hostile(_ violation: (String) -> DesignPackageViolation) -> [String] {
        let long = String(repeating: "a", count: 100_000)
        let escapes = "a\nb\u{1B}[31mc\u{202E}d\r\u{0}e" + String(repeating: "x", count: 100_000)
        let marks = "e" + String(repeating: "\u{301}", count: 100_000)
        return [long, escapes, marks].map { violation($0).description }
    }

    @Test("a violation prints an excerpt of the text it names: short, escaped, and marked when cut")
    func excerpts() {
        let violations: [(String) -> DesignPackageViolation] = [
            { .invalidID($0) }, { .invalidVersion($0) }, { .unknownPalette($0) }, { .unknownFontScheme($0) }, { .unknownKeys([$0]) },
        ]
        for violation in violations {
            for text in Self.hostile(violation) {
                #expect(text.count < 800)
                #expect(text.contains("…"))
                #expect(!text.contains("\n") && !text.contains("\r"))
                #expect(text.unicodeScalars.allSatisfy { $0.properties.generalCategory != .control && $0 != "\u{202E}" })
            }
        }
    }

    @Test("an excerpt keeps the first 64 scalars, escaped, and is not marked when nothing was cut")
    func excerptShape() {
        let exact = String(repeating: "a", count: 64)
        #expect(DesignPackageViolation.invalidID(exact).description == "invalid id \"\(exact)\"")
        #expect(DesignPackageViolation.invalidID(exact + "b").description == "invalid id \"\(exact)\"…")
        #expect(DesignPackageViolation.invalidID("a\nb\u{1B}c\u{202E}d").description == #"invalid id "a\nb\u{1B}c\u{202E}d""#)
    }

    @Test("a long list of unknown keys shows the first 16 and the count")
    func unknownKeys() {
        let keys = (1...20).map { "key\($0)" }
        let text = DesignPackageViolation.unknownKeys(keys).description
        #expect(text.hasPrefix("unknown keys (20): "))
        #expect(text.contains("\"key16\"") && !text.contains("\"key17\""))
        #expect(text.hasSuffix("…"))
        let few = DesignPackageViolation.unknownKeys(["a", "b"]).description
        #expect(few == #"unknown keys (2): "a", "b""#)
    }

    @Test("the violations keep the full text, so that tests and callers can compare it")
    func fullText() {
        let long = String(repeating: "a", count: 1_000)
        #expect(violations(of: designData(".cv{}", manifestExtra: ["defaultPalette": long])) == [.unknownPalette(long)])
        #expect(DesignPackageViolation.unknownPalette(long) != .unknownPalette(long + "b"))
    }

    // MARK: Version

    @Test("MAJOR.MINOR.PATCH is a version, and the manifest keeps its text", arguments: [
        "0.0.0", "1.0.0", "10.20.30", "1.0.10", "999999999.999999999.999999999",
    ])
    func validVersion(text: String) throws {
        let design = try DesignPackageValidator().validate(designData(".cv{}", manifestExtra: ["version": text]))
        #expect(design.manifest.version == DesignVersion(text) && design.manifest.version.text == text)
    }

    @Test("anything else is an invalid version", arguments: invalidVersions)
    func invalidVersion(text: String) {
        #expect(violations(of: designData(".cv{}", manifestExtra: ["version": text])) == [.invalidVersion(text)])
        #expect(DesignVersion(text) == nil)
    }

    @Test("a number JSON cannot hold is refused, never a crash")
    func overflowingNumber() {
        let json = #"{"manifest":{"id":"ok","name":"x","version":"1.0.0","description":"","defaultPalette":"ink","defaultFonts":"system","markupContract":1e999},"cssContent":".cv{}"}"#
        guard case .malformed? = violations(of: Data(json.utf8))?.first else { Issue.record("not refused as malformed"); return }
    }

    @Test("a version that is not a string is a malformed manifest", arguments: ["1", "1.5", "null", #"["1.0.0"]"#])
    func versionNotAString(json: String) throws {
        #expect(violations(of: designData(".cv{}", manifestExtra: ["version": try fragment(json)])) == [.malformed("manifest")])
    }

    @Test("versions are compared by number, part by part", arguments: orderedPairs)
    func ordering(greater: String, lesser: String) throws {
        let (high, low) = (try version(greater), try version(lesser))
        #expect(high > low)
        #expect(low < high)
        #expect(high != low)
    }

    @Test("equal versions compare equal")
    func equality() throws {
        let (first, second) = (try version("1.2.3"), try version("1.2.3"))
        #expect(first == second)
        #expect(first <= second && first >= second)
        #expect(!(first < second) && !(first > second))
    }

    @Test("a version has one spelling, and is hashable")
    func text() throws {
        for text in ["0.0.0", "1.2.3", "10.20.30", "999999999.999999999.999999999"] { #expect(try version(text).text == text) }
        #expect(Set([try version("1.2.3"), try version("1.2.3"), try version("1.2.4")]).count == 2)
    }

    @Test("a version is stored as its text, and a text that is not a version does not decode")
    func codable() throws {
        struct Holder: Codable, Equatable { var version: DesignVersion }
        let holder = Holder(version: try version("3.4.5"))
        let json = try JSONEncoder().encode(holder)
        #expect(try JSONDecoder().decode([String: String].self, from: json) == ["version": "3.4.5"])
        #expect(try JSONDecoder().decode(Holder.self, from: json) == holder)
        for bad in [#"{"version":"1.0"}"#, #"{"version":"01.0.0"}"#, #"{"version":1}"#, #"{"version":null}"#, "{}"] {
            #expect(throws: DecodingError.self) { _ = try JSONDecoder().decode(Holder.self, from: Data(bad.utf8)) }
        }
    }

    @Test("a manifest keeps its version typed, and stores it as text")
    func manifestVersion() throws {
        let manifest = DesignManifest(id: "clean", name: "Clean", version: try version("2.0.1"), description: "", defaultPalette: .ink, defaultFonts: .system)
        let object = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(manifest)) as? [String: Any])
        #expect(object["version"] as? String == "2.0.1")
        #expect(try JSONDecoder().decode(DesignManifest.self, from: JSONEncoder().encode(manifest)) == manifest)
    }
}

/// Packages whose manifest can be read and names no valid identifier, built step by step: a long literal array is slow
/// to type-check.
private let packagesWithoutIdentifier: [String] = {
    var texts: [String] = []
    texts.append(contentsOf: [#"{"manifest":{}}"#, #"{"manifest":{"id":5}}"#, #"{"manifest":{"id":null}}"#, #"{"manifest":{"id":["clean"]}}"#])
    texts.append(contentsOf: [#"{"manifest":{"id":""}}"#, #"{"manifest":{"id":"../clean"}}"#, #"{"manifest":{"id":"Clean"}}"#, #"{"manifest":{"id":"clean\n"}}"#])
    texts.append(#"{"manifest":{"id":"\#(String(repeating: "a", count: 65))"}}"#)
    return texts
}()

/// Packages that cannot be inspected: not JSON, not an object, or without a manifest object.
private let uninspectablePackages: [String] = {
    var texts: [String] = []
    texts.append(contentsOf: ["", "not JSON", "[]", "{}", "5", "null", #"{"manifest":[]}"#, #"{"manifest":"clean"}"#, #"{"manifest":null}"#, #"{"id":"clean"}"#])
    return texts
}()

@Suite("the identifier a package claims (#127)")
struct ClaimedIdentifierTests {
    @Test("a package's identifier is read whether or not the rest of the package passes the validator")
    func claimed() {
        let validator = DesignPackageValidator()
        #expect(validator.claimedIdentifier(in: designData(".cv-name{color:var(--color-primary)}", id: "clean")) == .identifier("clean"))
        let refused = designData(".cv{display:none}", id: "modern", extra: ["htmlContent": "<p>"], manifestExtra: ["version": "1"])
        #expect(violations(of: refused) != nil)
        #expect(validator.claimedIdentifier(in: refused) == .identifier("modern"))
        #expect(validator.claimedIdentifier(in: designData("", id: "a-1")) == .identifier("a-1"))
    }

    @Test("a package whose manifest names no valid identifier claims none", arguments: packagesWithoutIdentifier)
    func notClaimed(json: String) {
        #expect(DesignPackageValidator().claimedIdentifier(in: Data(json.utf8)) == .noIdentifier)
    }

    @Test("a package that is not JSON, not an object or without a manifest cannot be inspected", arguments: uninspectablePackages)
    func uninspectable(json: String) {
        #expect(DesignPackageValidator().claimedIdentifier(in: Data(json.utf8)) == .uninspectable)
    }

    @Test("a package nested far deeper than JSON allows cannot be inspected, and the validator rejects it the same way", arguments: [600, 100_000])
    func hostileNesting(depth: Int) throws {
        let open = String(repeating: "[", count: depth), close = String(repeating: "]", count: depth)
        let json = Data(#"{"manifest":{"id":"clean","deep":\#(open)\#(close)}}"#.utf8)
        let validator = DesignPackageValidator()
        #expect(json.count <= validator.maxBytes)
        #expect(validator.claimedIdentifier(in: json) == .uninspectable)
        #expect(violations(of: json) == [.malformed("not JSON")])
        #expect(validator.claimedIdentifier(in: Data(open.utf8)) == .uninspectable)
    }

    @Test("a package larger than the validator's cap cannot be inspected, whatever it claims")
    func tooLarge() {
        let data = designData(".cv-name{color:var(--color-primary)}", id: "clean")
        #expect(DesignPackageValidator(maxBytes: data.count).claimedIdentifier(in: data) == .identifier("clean"))
        #expect(DesignPackageValidator(maxBytes: data.count - 1).claimedIdentifier(in: data) == .uninspectable)
    }
}
