#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// What the rows of the examples sheet show in each appearance, drawn in a window of the test's own, so that dark mode
/// is drawn whatever the simulator's setting is (#633). An example's title and summary are the example's own text: no
/// pixel of them is the accent.
@MainActor
@Suite("ExamplesRowColour")
struct ExamplesRowColourTests {
    @Test(
        "An example's title and summary carry no colour in either appearance",
        arguments: [UIUserInterfaceStyle.light, .dark]
    )
    func rowReadsAsText(style: UIUserInterfaceStyle) throws {
        let list = List {
            Section {
                ExampleButton(title: "Site foreman", summary: "Ten years running building sites in the Netherlands.") {}
                ExampleButton(title: "Nurse", summary: "Night shifts on a surgical ward, three years.") {}
            }
        }
        let pixels = try Pixels(of: list, in: style)

        #expect(
            pixels.mostColourful.chroma < 0.12,
            "An example shows a colour in \(style.name): \(pixels.mostColourful.hex), as a button does."
        )
        #expect(
            pixels.brightest - pixels.darkest > 0.5,
            "The example's text stands out from its background in \(style.name)."
        )
        if style == .dark {
            #expect(pixels.background < 0.3, "The window was drawn dark; its background is \(pixels.background).")
        }
    }
}

private extension UIUserInterfaceStyle {
    var name: String { self == .dark ? "dark mode" : "light mode" }
}

/// The pixels of a view drawn in a window of one appearance.
@MainActor
private struct Pixels {
    struct Colour {
        let chroma: Double
        let hex: String
    }

    let mostColourful: Colour
    let brightest: Double
    let darkest: Double
    let background: Double

    init(of view: some View, in style: UIUserInterfaceStyle) throws {
        let size = CGSize(width: 390, height: 300)
        let host = UIHostingController(rootView: view)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.overrideUserInterfaceStyle = style
        host.overrideUserInterfaceStyle = style
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            host.view.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let cg = try #require(image.cgImage)
        let width = cg.width
        let height = cg.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(
            data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))

        var best = Colour(chroma: 0, hex: "#000000")
        var high = 0.0
        var low = 1.0
        for index in stride(from: 0, to: data.count, by: 4) {
            let red = Double(data[index]) / 255
            let green = Double(data[index + 1]) / 255
            let blue = Double(data[index + 2]) / 255
            let chroma = max(red, green, blue) - min(red, green, blue)
            let light = (red + green + blue) / 3
            high = max(high, light)
            low = min(low, light)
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
        background = (Double(data[0]) + Double(data[1]) + Double(data[2])) / 765
    }
}
#endif
