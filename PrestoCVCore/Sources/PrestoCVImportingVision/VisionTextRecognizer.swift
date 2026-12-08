#if canImport(Vision)
import CoreGraphics
import DiagnosticLogging
import Foundation
import PDFKit
import PrestoCVImporting
import Vision

/// Recognises the text of a PDF whose pages are images, a scan or a photo saved as a PDF, with Vision's
/// `RecognizeDocumentsRequest`, on the device (#167). PDFKit draws each page into a grey image of a fixed size,
/// whatever the page's box says (R8), and Vision reads its lines in the languages it is given; a page with no ink is
/// not given to it, and comes back with no word. Each line's words come with their box on a page 595 points wide, the
/// size of their line's height, no weight, how sure Vision is of the line, and the line's number on its page: Vision
/// reads the cells of a table's row as lines of their own. It decides nothing about the reading order, which the core
/// decides (ADR 0027). It opens no connection and keeps nothing.
///
/// It logs the pages, the blank pages and the words it read, and the limit that stopped it (ADR 0030): counts and
/// names, never a word.
public struct VisionTextRecognizer: TextRecognizing {
    private let languages: [CVLanguage]
    private let logger: any DiagnosticLogger

    /// - Parameter languages: the languages to read, the first the likeliest.
    public init(languages: [CVLanguage], logger: any DiagnosticLogger) {
        self.languages = languages
        self.logger = logger
    }

    /// Reads off the caller's actor: drawing a page and recognising its text take a while (R19).
    @concurrent public func layout(ofScannedPDF data: Data, limits: ImportLimits) async throws -> ExtractedLayout {
        do {
            let (pages, blank) = try await read(data, limits: limits)
            logger.info(.importing, "scan.read", .count("pages", pages.count), .count("blank", blank),
                        .count("words", pages.reduce(0) { $0 + $1.words.count }))
            return .pages(pages)
        } catch let reached as LimitReached {
            logger.notice(.importing, "scan.limit", .token("limit", reached.logName))
            throw reached
        }
    }

    // MARK: Pages

    /// The width every page is given: an A4 page's, so that the sizes of its text read as a PDF's do.
    static let pageWidth = 595.0
    /// The longer side of a page's image, in pixels: about 190 dots per inch on an A4 page.
    static let imageSide = 2_200.0

    /// The pages read, and how many of them were blank, which go to no recognition.
    @concurrent private func read(
        _ data: Data, limits: ImportLimits
    ) async throws -> (pages: [ExtractedPage], blank: Int) {
        try Task.checkCancellation()
        guard data.count <= limits.maximumPDFBytes else { throw LimitReached(.bytes) }
        guard let document = PDFDocument(data: data) else { throw ImportError.unreadable }
        // A PDF that opens with no password has `isLocked` false even when it is encrypted
        guard !document.isLocked else { throw ImportError.encrypted }
        guard document.pageCount > 0 else { throw ImportError.empty }
        guard document.pageCount <= limits.maximumPages else { throw LimitReached(.pages) }
        var request = RecognizeDocumentsRequest()
        request.textRecognitionOptions.recognitionLanguages = Self.visionLanguages(
            languages, among: request.supportedRecognitionLanguages
        )
        request.barcodeDetectionOptions.enabled = false
        var budget = (characters: limits.maximumCharacters, words: limits.maximumWords)
        var pages: [ExtractedPage] = []
        var blank = 0
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            guard let page = document.page(at: index), let drawn = Self.drawing(of: page) else {
                throw ImportError.unreadable
            }
            let size = CGSize(
                width: Self.pageWidth, height: Self.pageWidth * Double(drawn.image.height) / Double(drawn.image.width)
            )
            guard drawn.hasInk else {
                blank += 1
                pages.append(ExtractedPage(width: size.width, height: size.height, words: []))
                continue
            }
            let lines = try await request.perform(on: drawn.image).flatMap(\.document.text.lines)
            // A cancelled Vision request may fail with an error of its own: it is the cancellation that ends the import
            try Task.checkCancellation()
            let words = try Self.words(of: lines, on: size, budget: &budget)
            pages.append(ExtractedPage(width: size.width, height: size.height, words: words))
        }
        return (pages, blank)
    }

    /// Vision's names of the languages, among those it reads, in the order given.
    private static func visionLanguages(
        _ languages: [CVLanguage], among supported: [Locale.Language]
    ) -> [Locale.Language] {
        languages.compactMap { language in supported.first { $0.languageCode?.identifier == language.rawValue } }
    }

    /// A page drawn for the recognizer: its image, and whether anything is drawn on it.
    private struct Drawing {
        let image: CGImage
        /// Whether a pixel is darker than `inkBelow`. Vision takes seconds to find nothing on a blank page (#167), so a
        /// page without ink is read as one with no word, at once.
        let hasInk: Bool
    }

    /// The grey level, from 0 (black) to 255 (white), below which a pixel is ink: a light grey text (#BBB, 187) is ink,
    /// and so is a blurred one. A page whose paper or specks are darker goes to Vision, which only takes longer on it.
    static let inkBelow: UInt8 = 200

    /// The page drawn in shades of grey on white, its longer side `imageSide` pixels, turned as the page is shown; nil
    /// for a page with no area.
    private static func drawing(of page: PDFPage) -> Drawing? {
        let box = page.bounds(for: .cropBox)
        let shown = page.rotation % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width)
        guard shown.width.isFinite, shown.height.isFinite, shown.width >= 1, shown.height >= 1 else { return nil }
        let scale = imageSide / max(shown.width, shown.height)
        let width = max(1, Int((shown.width * scale).rounded()))
        let height = max(1, Int((shown.height * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .cropBox, to: context)
        guard let image = context.makeImage(), let pixels = context.data else { return nil }
        let rows = pixels.assumingMemoryBound(to: UInt8.self)
        let hasInk = (0..<height).contains { row in
            UnsafeBufferPointer(start: rows + row * context.bytesPerRow, count: width).contains { $0 < inkBelow }
        }
        return Drawing(image: image, hasInk: hasInk)
    }

    // MARK: Words

    /// The words of the lines Vision read, each with its box on the page (origin at the top left), the size of its
    /// line (the height of its box), how sure Vision is of its line and the line's number on the page.
    /// - Throws: `LimitReached` over the characters or the words left.
    private static func words(
        of lines: [RecognizedTextObservation], on page: CGSize, budget: inout (characters: Int, words: Int)
    ) throws -> [ExtractedWord] {
        var words: [ExtractedWord] = []
        for (number, line) in lines.enumerated() {
            guard let candidate = line.topCandidates(1).first else { continue }
            let text = candidate.string
            let characters = text.unicodeScalars.count
            guard characters <= budget.characters else { throw LimitReached(.characters) }
            budget.characters -= characters
            let lineBox = frame(of: line.boundingBox, on: page)
            let size = lineBox.height
            var start = text.startIndex
            while start < text.endIndex {
                guard let first = text[start...].firstIndex(where: { !$0.isWhitespace }) else { break }
                let end = text[first...].firstIndex(where: \.isWhitespace) ?? text.endIndex
                start = end
                let box = candidate.boundingBox(for: first..<end).map { frame(of: $0.boundingBox, on: page) } ?? lineBox
                guard words.count < budget.words else { throw LimitReached(.words) }
                words.append(ExtractedWord(
                    text: String(text[first..<end]),
                    frame: Rect(x: box.minX, y: lineBox.minY, width: box.width, height: lineBox.height), fontSize: size, isBold: false,
                    confidence: Double(candidate.confidence), recognizedLine: number
                ))
            }
        }
        budget.words -= words.count
        return words
    }

    /// A box Vision gives, its origin at the image's lower left and its sides fractions of the image's, on the page.
    private static func frame(of box: NormalizedRect, on page: CGSize) -> CGRect {
        let rect = box.cgRect
        return CGRect(
            x: rect.minX * page.width, y: (1 - rect.maxY) * page.height,
            width: rect.width * page.width, height: rect.height * page.height
        )
    }
}
#endif
