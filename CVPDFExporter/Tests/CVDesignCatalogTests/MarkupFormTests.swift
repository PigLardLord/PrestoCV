import CVRenderingTestSupport
import Foundation
import Testing
@testable import CVDesignCatalog

/// The forms of markup a manifest names (#1052); `DesignManifestTests` holds the entry's head alone.
@Suite("#1052 · the forms of markup a manifest names")
struct MarkupFormTests {
    private func design(_ extra: [String: Any] = [:]) throws -> ValidatedDesign {
        try DesignPackageValidator().validate(designData(".cv{}", manifestExtra: extra))
    }

    private func violations(_ extra: [String: Any]) -> [DesignPackageViolation] {
        do {
            _ = try design(extra)
            return []
        } catch { return (error as? DesignPackageRejected)?.violations ?? [] }
    }

    @Test("a manifest that names none has the first form of each, and writes no key for them")
    func defaults() throws {
        let found = try design()
        #expect(found.manifest.forms == MarkupForms() && found.stylesheet.forms == MarkupForms())
        let written = try JSONSerialization.jsonObject(with: JSONEncoder().encode(found.manifest)) as? [String: Any]
        #expect(written?.count == 7)
    }

    @Test("named forms reach the manifest and the stylesheet, and survive being stored")
    func named() throws {
        let found = try design(["entryHead": "twoLines", "header": "contactsBeside", "sectionTitle": "marked",
                                "descriptions": "bulleted", "inlineLists": "commas", "layout": "sideColumn",
                                "sideSections": ["skills", "languages"]])
        #expect(found.manifest.forms == DesignStoreContract.everyOtherForm && found.stylesheet.forms == found.manifest.forms)
        let stored = try JSONDecoder().decode(DesignManifest.self, from: JSONEncoder().encode(found.manifest))
        #expect(stored == found.manifest)
    }

    @Test("what is wrong with the layout and with another form is reported together (#469)")
    func severalUnknown() {
        #expect(violations(["header": "sidebar", "layout": "sideColumn", "sideSections": ["summary"]])
            == [.unknownForm("header", "sidebar"), .unknownSideSection("summary")])
    }

    @Test("an unknown form is reported by its key and its name, and one that is not a string is a malformed manifest",
          arguments: ["header", "sectionTitle", "descriptions", "inlineLists"])
    func unknown(key: String) {
        for form in ["", "Stacked", "sidebar", "marked "] { #expect(violations([key: form]) == [.unknownForm(key, form)]) }
        #expect(DesignPackageViolation.unknownForm(key, "a\n").description == "unknown \(key) \"a\\n\"")
        #expect(violations([key: 2]) == [.malformed("manifest")] && violations([key: NSNull()]) == [.malformed("manifest")])
    }
}
