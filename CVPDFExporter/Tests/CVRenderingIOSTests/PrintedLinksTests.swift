#if os(iOS)   // iOS only (R11)
import Testing
import Foundation
import PDFKit
import CVRendering
import CVRenderingIOS
import CVRenderingWebKitSupport
import CVRenderingPDFKitInspector
import CVRenderingTestSupport
import CVRenderingNativeTestSupport
import CVDesignCatalog
import CVBundledDesigns

/// Nested in the renderer's serialized suite, so no other test's render runs while these do.
extension IOSPDFRendererTests {
    @MainActor
    @Suite("#390 · the links of a printed PDF open")
    struct PrintedLinks {
        static func printed(_ html: String, finding finder: any PrintedLinkFinding) async throws -> RenderedPDF {
            let rules = try await SecureWebViewConfiguration.compileRules()
            return try await IOSPDFRenderer(rules: rules, linkFinder: finder, clock: ContinuousClock()).render(html: html, page: .a4)
        }

        static func html(design name: String, fonts: FontScheme?) async throws -> String {
            let package = try #require(try await BundleDesignSource().bundledPackages().first { $0.name == name })
            let design = try DesignPackageValidator().validate(package.data)
            return try LinkDocument.rendered(with: design, fonts: fonts ?? design.manifest.defaultFonts).html
        }

        /// Each annotation of the PDF: its destination, and the words PDFKit reads under it.
        static func links(in pdf: RenderedPDF) throws -> [(destination: String, words: String)] {
            let document = try #require(PDFDocument(data: pdf.data))
            return (0..<document.pageCount).compactMap(document.page(at:)).flatMap { page in
                page.annotations.map { annotation in
                    let middle = annotation.bounds.insetBy(dx: 0.5, dy: annotation.bounds.height * 0.3)
                    let words = page.selection(for: middle)?.string ?? ""
                    return (annotation.url?.absoluteString ?? "", words.filter { !$0.isWhitespace })
                }
            }
        }

        @Test("every link of a CV opens from its own words and from no others, in every design",
              arguments: ["compact", "line", "minimal", "modern", "professional"])
        func bundled(design: String) async throws {
            try await Self.check(try await Self.html(design: design, fonts: nil))
        }

        @Test("and in every font scheme", arguments: FontScheme.allCases)
        func fonts(fonts: FontScheme) async throws { try await Self.check(try await Self.html(design: "minimal", fonts: fonts)) }

        static func check(_ html: String) async throws {
            let links = try links(in: try await printed(html, finding: PDFKitLinkFinder()))
            // The summary names the site too, twice.
            let expected = Dictionary(grouping: LinkDocument.destinations + [LinkDocument.site, LinkDocument.site], by: \.self).mapValues { $0.joined() }
            #expect(Dictionary(grouping: links, by: \.destination).mapValues { $0.map(\.words).joined() } == expected)
            #expect(links.count(where: { $0.destination == LinkDocument.long }) > 1, "the long link should wrap")
        }

        @Test("a PDF with its links is otherwise the PDF without them")
        func nothingElseChanges() async throws {
            let html = try await Self.html(design: "modern", fonts: nil), inspector = PDFKitInspector()
            let plain = try await Self.printed(html, finding: StubFinder()), linked = try await Self.printed(html, finding: PDFKitLinkFinder())
            #expect(try Self.links(in: plain).isEmpty && !Self.links(in: linked).isEmpty)
            #expect(linked.pageCount == plain.pageCount && linked.requiredPages == plain.requiredPages && plain.pageCount > 1)
            #expect(inspector.text(of: linked.data) == inspector.text(of: plain.data))
            #expect(inspector.layout(of: linked.data) == inspector.layout(of: plain.data))
            func properties(_ pdf: RenderedPDF) throws -> [String: String] {
                let all = try #require(PDFDocument(data: pdf.data)?.documentAttributes)
                return Dictionary(uniqueKeysWithValues: all.map { ("\($0.key)", $0.value is Date ? "a date" : "\($0.value)") })
            }
            #expect(try properties(linked) == properties(plain))
        }

        @Test("a destination the builder would refuse, or that its text does not say, does not open", arguments: [
            ("javascript:alert(1)", "javascript:alert(1)"), ("file:///etc/passwd", "file:///etc/passwd"),
            ("https://evil.example/", "https://bank.example/"), ("https://ann:pw@evil.example/", "https://ann:pw@evil.example/"),
        ])
        func hostile(destination: String, text: String) async throws {
            let good = "https://good.example/"
            let html = "<!DOCTYPE html><body><p><a href=\"\(destination)\">\(text)</a></p><p><a href=\"\(good)\">\(good)</a></p>"
            let links = try Self.links(in: try await Self.printed(html, finding: PDFKitLinkFinder()))
            #expect(links.map(\.destination) == [good])
        }
    }
}
#endif
