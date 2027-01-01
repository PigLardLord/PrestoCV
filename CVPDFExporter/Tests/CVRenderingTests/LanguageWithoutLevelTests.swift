import Testing
import Foundation
import CVDocumentModel
import CVDesignCatalog
import CVRendering
import CVRenderingTestSupport
import CVBundledDesigns
import CVBundledHeadings

/// A language whose level the person did not give (#1043, ADR 0052): its name is all it prints.
@Suite("A language with no level prints its name alone (#1043)")
struct LanguageWithoutLevelTests {
    /// The languages section of a CV with `languages`, in `design`.
    private func rendered(_ languages: [LanguageItem], with design: ValidatedDesign) throws -> RenderedDocument {
        let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: "en")
        let document = CVDocument(language: "en", person: Person(name: "Ada"), sections: [.languages(languages)])
        return DocumentHTMLBuilder().render(document, stylesheet: design.stylesheet,
                                            palette: design.manifest.defaultPalette.palette,
                                            fonts: design.manifest.defaultFonts, headings: headings)
    }

    /// Every paragraph of a language in `html`, whole.
    private func paragraphs(in html: String) -> [String] {
        html.components(separatedBy: #"<p class="cv-language">"#).dropFirst().map { part in
            #"<p class="cv-language">"# + (part.components(separatedBy: "</p>").first ?? "") + "</p>"
        }
    }

    @Test("In every bundled design: no level element, space or sign after the name; a level beside it prints as before")
    func nameAloneInEveryDesign() async throws {
        let packages = try await BundleDesignSource().bundledPackages()
        #expect(!packages.isEmpty)
        for package in packages {
            let design = try DesignPackageValidator().validate(package.data)
            let page = try rendered([LanguageItem(language: "English"),
                                     LanguageItem(language: "Italian", level: .native)],
                                    with: design)
            #expect(paragraphs(in: page.html) == [
                #"<p class="cv-language">English</p>"#,
                #"<p class="cv-language">Italian <span class="cv-language-level">Native</span></p>"#,
            ], "\(package.name)")
            #expect(Array(page.textNodes.suffix(3)) == ["English", "Italian ", "Native"], "\(package.name)")

            let pdf = try await FakePDFRenderer().render(html: page.html, page: .a4)
            let text = try #require(MinimalPDFInspector().text(of: pdf.data), "\(package.name)")
            #expect(DocumentCompleteness.missing(in: text, expected: page.textNodes).isEmpty, "\(package.name)")
        }
    }
}
