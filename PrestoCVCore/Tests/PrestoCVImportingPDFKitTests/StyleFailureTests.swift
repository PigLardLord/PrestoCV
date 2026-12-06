#if canImport(PDFKit)
import CoreText
import DiagnosticLogging
import DiagnosticLoggingTestSupport
import Foundation
import PDFKit
import Testing
import PrestoCVImporting
@testable import PrestoCVImportingPDFKit

/// PDFKit sometimes raises an Objective-C exception while it builds the attributed string of a page, which holds the
/// styles of its text (#428). A page whose style cannot be read is read as plain text: its words, each sized from the
/// height of its letters, and the failure is logged by its page and its kind.
@Suite("Reading a page whose style PDFKit cannot read")
struct StyleFailureTests {

    /// A page whose attributed string raises the exception PDFKit raised.
    private final class UnstyledPage: PDFPage, @unchecked Sendable {
        override var attributedString: NSAttributedString? {
            NSException(
                name: .invalidArgumentException,
                reason: "*** -[__NSDictionaryM setObject:forKey:]: object cannot be nil (key: NSFont)", userInfo: nil
            ).raise()
            return nil
        }
    }

    /// Makes `UnstyledPage`s of a document.
    private final class UnstyledPages: NSObject, PDFDocumentDelegate {
        func classForPage() -> AnyClass { UnstyledPage.self }
    }

    private func drawnPDF() throws -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        for lines in [["Lena Hartmann", "Elektrikerin in Leipzig"], ["Berufserfahrung"]] {
            context.beginPDFPage(nil)
            for (row, line) in lines.enumerated() {
                context.textPosition = CGPoint(x: 50, y: 790 - CGFloat(row) * 16)
                CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: [.font: font])), context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    private func page(_ index: Int, of data: Data, delegate: (any PDFDocumentDelegate)?) throws -> (PDFDocument, PDFPage) {
        let document = try #require(PDFDocument(data: data))
        document.delegate = delegate
        return (document, try #require(document.page(at: index)))
    }

    private func budget() -> PDFKitTextExtractor.Budget {
        PDFKitTextExtractor.Budget(characters: 100_000, words: 20_000)
    }

    @Test("A page whose style cannot be read still gives its words, sized from their letters, and logs the failure")
    func unreadableStyle() throws {
        let logger = RecordingLogger()
        let pages = UnstyledPages()
        let data = try drawnPDF()
        let (document, unstyled) = try page(1, of: data, delegate: pages)
        _ = document
        #expect(unstyled is UnstyledPage)
        let (_, normal) = try page(1, of: data, delegate: nil)
        var left = budget()
        var leftNormal = budget()

        let read = try PDFKitTextExtractor(logger: logger).words(of: unstyled, at: 1, budget: &left)
        let styled = try PDFKitTextExtractor(logger: SilentLogger()).words(of: normal, at: 1, budget: &leftNormal)

        #expect(read.words.map(\.text) == ["Berufserfahrung"])
        #expect(read.words.map(\.text) == styled.words.map(\.text))
        let word = try #require(read.words.first)
        #expect(word.fontSize > 0)
        #expect(!word.isBold)
        #expect(left.words == leftNormal.words)

        let failure = try #require(logger.entry("pdf.style"))
        #expect(failure.level == .notice)
        #expect(failure.category == LogCategory("import"))
        #expect(failure.value("page") == .count(1))
        #expect(failure.value("error") == .error(type: "StyleUnreadable", code: "invalidArgument"))
        #expect(!failure.line.contains("NSFont"))
    }

    @Test("A page whose style is read logs nothing of the kind")
    func readableStyle() throws {
        let logger = RecordingLogger()
        let (_, normal) = try page(0, of: drawnPDF(), delegate: nil)
        var left = budget()

        let read = try PDFKitTextExtractor(logger: logger).words(of: normal, at: 0, budget: &left)

        #expect(read.words.map(\.text) == ["Lena", "Hartmann", "Elektrikerin", "in", "Leipzig"])
        #expect(logger.entry("pdf.style") == nil)
    }
}
#endif
