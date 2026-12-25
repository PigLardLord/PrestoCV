#if os(iOS)
import SwiftUI
import Testing
import UIKit

// The pixels of a view drawn in a window of the test's own, in one appearance: the tests of the colours of the design
// system read them (`PageRowColourTests`, `StatusLineTests`, `ExamplesRowColourTests`, `ListRowColourTests`,
// `RemovalRowColourTests`).

extension UIUserInterfaceStyle {
    var name: String { self == .dark ? "dark mode" : "light mode" }
}

/// The pixels of a view drawn in a window of one appearance.
@MainActor
struct Pixels {
    struct Colour {
        let chroma: Double
        let hex: String
    }

    let mostColourful: Colour
    let brightest: Double
    let darkest: Double
    let background: Double
    /// The pixels that differ from the ground (the first pixel) by more than 0.1 in some channel: how much is drawn.
    /// The step counts the strokes of the letters and of the mark, and leaves out the faintest pixels at their edges,
    /// which depend on where a stroke falls on the pixel grid more than on what is drawn.
    let drawn: Int
    /// How much ink is drawn: the sum, over the pixels, of how far each one's lightness is from the ground's. The same
    /// shapes in a fainter grey give less, in the colour of the text more.
    let ink: Double
    /// Each pixel's red, green and blue, from 0 to 1, in the order of the image
    private let colours: [(red: Double, green: Double, blue: Double)]

    /// How many pixels are of a colour that `matches` accepts, given its red, green and blue from 0 to 1.
    func count(where matches: (_ red: Double, _ green: Double, _ blue: Double) -> Bool) -> Int {
        colours.count { matches($0.red, $0.green, $0.blue) }
    }
    /// The width of the window, in points, which are pixels here
    let width: Int
    /// The height of the window, in points
    let height: Int
    /// Red, green, blue and alpha of each pixel, row by row
    private let data: [UInt8]

    init(of view: some View, in style: UIUserInterfaceStyle) throws {
        let size = CGSize(width: 390, height: 300)
        let window = try Self.window(showing: view, size: size, in: style)
        try self.init(of: window)
    }

    /// A window of the test's own that shows `view`, for a test that changes something before it reads the pixels.
    static func window(
        showing view: some View, size: CGSize = CGSize(width: 390, height: 300), in style: UIUserInterfaceStyle
    ) throws -> UIWindow {
        let host = UIHostingController(rootView: view)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.overrideUserInterfaceStyle = style
        window.rootViewController = host
        window.showForTheTest()
        host.view.frame = window.bounds
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        return window
    }

    /// The pixels `window` shows now.
    init(of window: UIWindow) throws {
        let size = window.bounds.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let cg = try #require(image.cgImage)
        let width = cg.width
        let height = cg.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        self.width = width
        self.height = height
        let context = try #require(CGContext(
            data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))

        var best = Colour(chroma: 0, hex: "#000000")
        var high = 0.0
        var low = 1.0
        var count = 0
        var sum = 0.0
        var each: [(red: Double, green: Double, blue: Double)] = []
        each.reserveCapacity(width * height)
        let ground = (Double(data[0]) / 255, Double(data[1]) / 255, Double(data[2]) / 255)
        let groundLight = (ground.0 + ground.1 + ground.2) / 3
        for index in stride(from: 0, to: data.count, by: 4) {
            let red = Double(data[index]) / 255
            let green = Double(data[index + 1]) / 255
            let blue = Double(data[index + 2]) / 255
            let chroma = max(red, green, blue) - min(red, green, blue)
            let light = (red + green + blue) / 3
            each.append((red: red, green: green, blue: blue))
            high = max(high, light)
            low = min(low, light)
            sum += abs(light - groundLight)
            if max(abs(red - ground.0), abs(green - ground.1), abs(blue - ground.2)) > 0.1 {
                count += 1
            }
            if chroma > best.chroma {
                best = Colour(
                    chroma: chroma,
                    hex: String(format: "#%02X%02X%02X", data[index], data[index + 1], data[index + 2])
                )
            }
        }
        mostColourful = best
        brightest = high
        darkest = low
        drawn = count
        ink = sum
        colours = each
        background = (Double(data[0]) + Double(data[1]) + Double(data[2])) / 765
        self.data = data
    }

    /// How light the pixel at `x`, `y` is: the mean of its channels, from 0 (black) to 1 (white).
    func lightness(x: Int, y: Int) -> Double {
        let at = (y * width + x) * 4
        return (Double(data[at]) + Double(data[at + 1]) + Double(data[at + 2])) / 765
    }
}
#endif
