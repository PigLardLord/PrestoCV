#if os(iOS)
import Testing
import UIKit
@testable import PrestoCV

/// The pages saved in the document camera become the one PDF the import reads (#167): a page per picture, in the order
/// they were taken, as wide as an A4 page, each picture scaled down to at most 2200 pixels on its longer side and kept
/// as a JPEG, so that ten pages stay well under the import's 20 MB; a page is never larger or smaller than a PDF holds.
@MainActor
@Suite("The PDF of a scan")
struct CameraScanTests {

    @Test("Each picture is a page as wide as an A4 page, in the order taken")
    func eachPictureIsAPage() async throws {
        let scan = CameraScan(pictures: Pictures([picture(3000, 4000), picture(800, 600)]), count: 2)

        let document = try #require(Self.document(try await scan.pdf()))

        #expect(document.numberOfPages == 2)
        let first = try #require(document.page(at: 1)).getBoxRect(.mediaBox)
        let second = try #require(document.page(at: 2)).getBoxRect(.mediaBox)
        #expect(first.width == CameraScan.pageWidth)
        #expect(abs(first.height - 595 * 4 / 3) < 0.01, "A portrait sheet keeps its proportions: \(first)")
        #expect(second.width == CameraScan.pageWidth)
        #expect(abs(second.height - 595 * 0.75) < 0.01, "A landscape sheet keeps its proportions: \(second)")
    }

    @Test("A large picture is scaled down to 2200 pixels and kept as a JPEG; a small one keeps its size")
    func aLargePictureIsScaledDown() async throws {
        let scan = CameraScan(pictures: Pictures([picture(3000, 4000), picture(800, 600)]), count: 2)

        let document = try #require(Self.document(try await scan.pdf()))
        let large = Self.pictures(on: try #require(document.page(at: 1)))
        let small = Self.pictures(on: try #require(document.page(at: 2)))
        #expect(large.map(\.width) == [1650] && large.map(\.height) == [2200], "\(large)")
        #expect(small.map(\.width) == [800] && small.map(\.height) == [600], "\(small)")
        #expect((large + small).allSatisfy { $0.filter == "DCTDecode" }, "\(large + small)")
    }

    @Test("A thin picture is at least a pixel on each side, on a page of a size a PDF holds", arguments: [
        (1, 6000, 1, 2200), (5, 6000, 2, 2200), (6000, 1, 2200, 1),
    ])
    func aThinPictureFitsAPage(width: Int, height: Int, storedWidth: Int, storedHeight: Int) async throws {
        let scan = CameraScan(pictures: Pictures([picture(width, height)]), count: 1)

        let document = try #require(Self.document(try await scan.pdf()))
        let page = try #require(document.page(at: 1))
        let stored = Self.pictures(on: page)
        #expect(stored.map(\.width) == [storedWidth] && stored.map(\.height) == [storedHeight], "\(stored)")
        let box = page.getBoxRect(.mediaBox)
        // The PDF keeps the box's numbers in a few decimals
        let sides = (CameraScan.shortestPage - 0.01)...(CameraScan.longestPage + 0.01)
        #expect(sides.contains(box.width) && sides.contains(box.height), "A PDF holds 3 to 14400 points: \(box)")
        let proportions = (box.width / box.height) / (CGFloat(storedWidth) / CGFloat(storedHeight))
        #expect(abs(proportions - 1) < 0.001, "The page keeps the picture's proportions: \(box)")
    }

    @Test("A scan cancelled before it is made asks for no picture")
    func aCancelledScanAsksForNoPicture() async {
        let pictures = Pictures([picture(100, 100)])
        let task = Task { try await CameraScan(pictures: pictures, count: 1).pdf() }
        task.cancel()

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(pictures.asked == 0)
    }

    // MARK: - Helpers

    /// A white sheet with a black line, `width` by `height` pixels.
    private func picture(_ width: Int, _ height: Int) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: width, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.black.setFill()
            context.fill(CGRect(x: 10, y: 10, width: width / 2, height: 20))
        }
    }

    private static func document(_ data: Data) -> CGPDFDocument? {
        CGDataProvider(data: data as CFData).flatMap(CGPDFDocument.init)
    }

    /// The width, height and compression of each picture on the page, as the PDF stores them.
    private static func pictures(on page: CGPDFPage) -> [Stored] {
        var resources: CGPDFDictionaryRef?
        var objects: CGPDFDictionaryRef?
        guard let dictionary = page.dictionary,
              CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources), let resources,
              CGPDFDictionaryGetDictionary(resources, "XObject", &objects), let objects else { return [] }
        var found: [Stored] = []
        CGPDFDictionaryApplyBlock(objects, { _, object, _ in
            var stream: CGPDFStreamRef?
            guard CGPDFObjectGetValue(object, .stream, &stream), let stream,
                  let info = CGPDFStreamGetDictionary(stream) else { return true }
            var width: CGPDFInteger = 0
            var height: CGPDFInteger = 0
            var filter: UnsafePointer<CChar>?
            _ = CGPDFDictionaryGetInteger(info, "Width", &width)
            _ = CGPDFDictionaryGetInteger(info, "Height", &height)
            _ = CGPDFDictionaryGetName(info, "Filter", &filter)
            found.append(Stored(width: width, height: height, filter: filter.map { String(cString: $0) } ?? ""))
            return true
        }, nil)
        return found
    }
}

/// A picture as the PDF stores it.
private struct Stored {
    let width: Int
    let height: Int
    let filter: String
}

/// The pictures of a test's scan, which count how many times the PDF asked for one.
@MainActor
private final class Pictures: ScanPictures {
    private let pictures: [UIImage]
    private(set) var asked = 0

    init(_ pictures: [UIImage]) {
        self.pictures = pictures
    }

    func picture(at index: Int) -> UIImage {
        asked += 1
        return pictures[index]
    }
}
#endif
