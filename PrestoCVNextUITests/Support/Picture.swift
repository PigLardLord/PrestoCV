import UIKit
import XCTest

/// A colour as the screen shows it, each channel from 0 to 1.
struct InkColour: CustomStringConvertible {
    let red: Double
    let green: Double
    let blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(rgb key: UInt32) {
        self.init(
            red: Double(key >> 16 & 255) / 255, green: Double(key >> 8 & 255) / 255, blue: Double(key & 255) / 255)
    }

    /// How far apart its channels are: 0 for a grey, 0.85 for the accent of dark mode.
    var chroma: Double { max(red, green, blue) - min(red, green, blue) }

    /// The mean of its channels, from 0 (black) to 1 (white).
    var brightness: Double { (red + green + blue) / 3 }

    var description: String {
        String(format: "#%02X%02X%02X (chroma %.2f)", Int(red * 255), Int(green * 255), Int(blue * 255), chroma)
    }
}

/// The pixels of a screenshot, in sRGB.
struct Picture {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    /// The pixels of `element` as the screen shows them: the app's screenshot, cut to the element's frame. An element's
    /// own screenshot is drawn light whatever the appearance of the device.
    /// Nil, with an issue recorded, when the element's frame lies outside the screenshot.
    @MainActor
    init?(of element: XCUIElement, in app: XCUIApplication) {
        let image = app.screenshot().image
        let scale = image.scale
        let frame = element.frame
        let area = CGRect(
            x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
        guard let cropped = image.cgImage?.cropping(to: area) else {
            XCTFail("The frame \(frame) of the element is outside the screenshot")
            return nil
        }
        self.init(UIImage(cgImage: cropped))
    }

    init(_ image: UIImage) {
        let cg = image.cgImage!
        let width = cg.width
        let height = cg.height
        self.width = width
        self.height = height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        data.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        bytes = data
    }

    /// The colour most of an area has.
    func background(in area: CGRect) -> InkColour {
        InkColour(rgb: mostCommon(in: area) ?? 0)
    }

    /// The colour of the text in an area: the pixel farthest from the background, which is the colour most of the area
    /// has.
    func ink(in area: CGRect) -> InkColour {
        let counts = histogram(in: area)
        guard let background = counts.max(by: { $0.value < $1.value })?.key else {
            return InkColour(red: 0, green: 0, blue: 0)
        }
        var best = background
        var distance = 0
        for key in counts.keys {
            let far = Self.distance(key, background)
            if far > distance { distance = far; best = key }
        }
        return Self.colour(best)
    }

    private func histogram(in area: CGRect) -> [UInt32: Int] {
        let x0 = max(0, Int(area.minX)), x1 = min(width, Int(area.maxX))
        let y0 = max(0, Int(area.minY)), y1 = min(height, Int(area.maxY))
        var counts: [UInt32: Int] = [:]
        for y in y0..<y1 {
            for x in x0..<x1 { counts[pixel(x, y), default: 0] += 1 }
        }
        return counts
    }

    private func mostCommon(in area: CGRect) -> UInt32? {
        histogram(in: area).max(by: { $0.value < $1.value })?.key
    }

    private func pixel(_ x: Int, _ y: Int) -> UInt32 {
        let at = (y * width + x) * 4
        return UInt32(bytes[at]) << 16 | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2])
    }

    private static func distance(_ a: UInt32, _ b: UInt32) -> Int {
        let (ar, ag, ab) = (Int(a >> 16 & 255), Int(a >> 8 & 255), Int(a & 255))
        let (br, bg, bb) = (Int(b >> 16 & 255), Int(b >> 8 & 255), Int(b & 255))
        return abs(ar - br) + abs(ag - bg) + abs(ab - bb)
    }

    private static func colour(_ key: UInt32) -> InkColour { InkColour(rgb: key) }
}
