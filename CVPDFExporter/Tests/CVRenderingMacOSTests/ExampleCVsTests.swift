#if os(macOS)   // macOS only (R11)
import Testing
import Foundation
import PDFKit
import CVDocumentModel
import CVDesignCatalog
import CVRendering
import CVRenderingMacOS
import CVRenderingWebKitSupport
import CVBundledDesigns
import CVBundledHeadings

/// #644 · Compact exists to print a CV on fewer pages: the five example CVs (invented people), as the macOS renderer
/// prints them, take two pages in Compact and three in Professional.
///
/// It sits among the macOS renderer's own suites, which run one after the other: the renderer refuses a third print while
/// two are still running, so a suite of its own, beside them, would be refused.
extension MacPDFRendererTests {
    @MainActor
    @Suite("#644 · the example CVs in Compact and in Professional")
    struct ExampleCVs {
        /// The example CVs, one file each, in the folder the test bundle holds.
        nonisolated static let examples = ["academic", "business", "creative", "healthcare", "technical"]

        @Test("every example CV takes fewer pages in Compact than in Professional: two against three", arguments: examples)
        func compactIsShorter(example: String) async throws {
            let url = try #require(Bundle.module.url(forResource: example, withExtension: "json", subdirectory: "ExampleCVs"))
            let document = try JSONDecoder().decode(CVDocument.self, from: Data(contentsOf: url))
            let compact = try await Self.pages(of: document, design: "compact")
            let professional = try await Self.pages(of: document, design: "professional")
            #expect(compact < professional, "\(example): Compact \(compact) pages, Professional \(professional)")
            #expect(compact == 2, "\(example): Compact prints on two pages")
            #expect(professional == 3, "\(example): Professional prints on three pages")
        }

        private static func pages(of document: CVDocument, design name: String) async throws -> Int {
            let rules = try await SecureWebViewConfiguration.compileRules()
            let renderer = MacPDFRenderer(rules: rules, clock: ContinuousClock())
            let headings = try HeadingsCatalog(source: BundleHeadingTableSource()).headings(for: document.language)
            let package = try #require(try await BundleDesignSource().bundledPackages().first { $0.name == name })
            let design = try DesignPackageValidator().validate(package.data)
            let html = DocumentHTMLBuilder().build(document, stylesheet: design.stylesheet, palette: design.manifest.defaultPalette.palette,
                                                   fonts: design.manifest.defaultFonts, headings: headings)
            let pdf = try await renderer.render(html: html, page: .a4)
            #expect(!pdf.truncated, "\(name): the PDF is complete")
            return try #require(PDFDocument(data: pdf.data)).pageCount
        }
    }
}
#endif
