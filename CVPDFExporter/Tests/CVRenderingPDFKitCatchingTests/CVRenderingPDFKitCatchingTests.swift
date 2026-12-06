#if canImport(PDFKit)
import CoreText
import Foundation
import PDFKit
import Testing
import CVRenderingPDFKitCatching

/// PDFKit sometimes raises an Objective-C exception while it builds an attributed string (#428). Swift cannot catch it,
/// so `CVRenderingPDFKitCatching` calls PDFKit inside `@try` and gives back an error. The stand-ins here raise the exception PDFKit raised.
@Suite("Reading PDFKit's attributed strings without an exception ending the process")
struct CVRenderingPDFKitCatchingTests {

    private static let reason = "*** -[__NSDictionaryM setObject:forKey:]: object cannot be nil (key: NSFont)"

    /// A page whose attributed string raises, as PDFKit's did.
    private final class RaisingPage: PDFPage, @unchecked Sendable {
        override var attributedString: NSAttributedString? {
            NSException(name: .invalidArgumentException, reason: CVRenderingPDFKitCatchingTests.reason, userInfo: nil).raise()
            return nil
        }
    }

    /// A selection whose attributed string raises, as PDFKit's did.
    private final class RaisingSelection: PDFSelection, @unchecked Sendable {
        override var attributedString: NSAttributedString? {
            NSException(name: .invalidArgumentException, reason: CVRenderingPDFKitCatchingTests.reason, userInfo: nil).raise()
            return nil
        }
    }

    /// A one-page PDF drawn when the test runs, with a line of text.
    private func drawnPage() throws -> PDFPage {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.textPosition = CGPoint(x: 50, y: 790)
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "Lena Hartmann", attributes: [.font: font])), context)
        context.endPDFPage()
        context.closePDF()
        return try #require(PDFDocument(data: data as Data)?.page(at: 0))
    }

    @Test("A page that raises gives an error with the exception's name and reason, and no attributed string")
    func pageRaises() throws {
        let error = try #require(throws: NSError.self) { try CVRenderingPDFKitCatching.attributedString(ofPage: RaisingPage()) }

        #expect(error.domain == CVRenderingPDFKitCatchingErrorDomain)
        #expect(error.code == CVRenderingPDFKitCatchingErrorCode.exceptionRaised.rawValue)
        #expect(error.userInfo[CVRenderingPDFKitCatchingExceptionNameKey] as? String == NSExceptionName.invalidArgumentException.rawValue)
        #expect(error.localizedFailureReason == Self.reason)
    }

    @Test("A selection that raises gives an error with the exception's name and reason, and no attributed string")
    func selectionRaises() throws {
        let error = try #require(throws: NSError.self) { try CVRenderingPDFKitCatching.attributedString(ofSelection: RaisingSelection(document: PDFDocument())) }

        #expect(error.domain == CVRenderingPDFKitCatchingErrorDomain)
        #expect(error.code == CVRenderingPDFKitCatchingErrorCode.exceptionRaised.rawValue)
        #expect(error.userInfo[CVRenderingPDFKitCatchingExceptionNameKey] as? String == NSExceptionName.invalidArgumentException.rawValue)
        #expect(error.localizedFailureReason == Self.reason)
    }

    @Test("A normal page gives the attributed string PDFKit gives")
    func normalPage() throws {
        let page = try drawnPage()
        let expected = try #require(page.attributedString)

        let read = try CVRenderingPDFKitCatching.attributedString(ofPage: page)

        #expect(read.string == expected.string)
        #expect(read.string.contains("Lena Hartmann"))
        #expect(read.length == expected.length)
    }

    @Test("A normal selection gives the attributed string PDFKit gives")
    func normalSelection() throws {
        let page = try drawnPage()
        let selection = try #require(page.selection(for: NSRange(location: 0, length: page.numberOfCharacters)))
        let expected = try #require(selection.attributedString)

        let read = try CVRenderingPDFKitCatching.attributedString(ofSelection: selection)

        #expect(read.string == expected.string)
        #expect(read.length == expected.length)
    }

    @Test("A page that gives no attributed string, and raises nothing, is an error of its own")
    func noAttributedString() throws {
        let error = try #require(throws: NSError.self) { try CVRenderingPDFKitCatching.attributedString(ofPage: PDFPage()) }

        #expect(error.domain == CVRenderingPDFKitCatchingErrorDomain)
        #expect(error.code == CVRenderingPDFKitCatchingErrorCode.noAttributedString.rawValue)
        #expect(error.userInfo[CVRenderingPDFKitCatchingExceptionNameKey] == nil)
    }
}
#endif
