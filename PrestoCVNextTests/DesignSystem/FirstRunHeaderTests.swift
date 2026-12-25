import SwiftUI
import Testing
#if os(iOS)
import UIKit
#endif
@testable import PrestoCV

/// The welcome of the first run (`FirstRunHeader`, #695): its ground is the brand's deep green, a value of its own in
/// each appearance, and its white words reach 4.5:1 on it in both.
@MainActor
@Suite("FirstRunHeader")
struct FirstRunHeaderTests {
    @Test("White words reach 4.5:1 on the brand's green", arguments: [ColorScheme.light, .dark])
    func wordsRead(scheme: ColorScheme) {
        let ratio = Self.contrast(Self.resolved(.tileSymbol, in: scheme), Self.resolved(.brand, in: scheme))

        #expect(ratio >= 4.5, "White on the brand's green reaches \(ratio):1 in \(scheme)")
    }

    @Test("The brand's green is deeper in dark mode, so the dark case measures a dark value")
    func darkModeHasItsOwnGreen() {
        let light = Self.hex(Self.resolved(.brand, in: .light))
        let dark = Self.hex(Self.resolved(.brand, in: .dark))

        #expect(light == "#0E3B34", "The brand's green is \(light) in light mode")
        #expect(dark == "#0A2925", "The brand's green is \(dark) in dark mode")
    }

    #if os(iOS)
    @Test("The covers open once: they stay open when the welcome comes back from the dense layout")
    func coversOpenOnce() throws {
        let size = TextSizeSwitch()
        let screen = try HeaderScreen(size: size)

        let open = screen.orangePixelsAtRest(atLeast: 1000)
        #expect(open > 1000, "The covers opened when the welcome first appeared: \(open) orange pixels")

        size.value = .accessibility3
        screen.settle(seconds: 0.2)
        #expect(screen.orangePixels() == 0, "The dense layout shows no covers")

        // Drawn at once, before a fan that opened again could be nearly open (`Motion.fan` takes 0.7 s).
        size.value = .large
        screen.settle(seconds: 0.02)
        let back = screen.orangePixels()
        #expect(
            back * 10 >= open * 9,
            "Back from the dense layout, the covers are already open (\(back) orange pixels, \(open) when open)"
        )
    }
    #endif

    // MARK: - Resolving and measuring

    private static func resolved(_ colour: Color, in scheme: ColorScheme) -> Color.Resolved {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        return colour.resolve(in: environment)
    }

    private static func hex(_ colour: Color.Resolved) -> String {
        let parts = [colour.red, colour.green, colour.blue].map { Int((Double($0) * 255).rounded()) }
        return "#" + parts.map { String($0, radix: 16, uppercase: true) }.map { $0.count == 1 ? "0" + $0 : $0 }.joined()
    }

    /// The contrast of WCAG 2: the relative luminance of each colour, from its linear components
    private static func contrast(_ first: Color.Resolved, _ second: Color.Resolved) -> Double {
        func luminance(_ colour: Color.Resolved) -> Double {
            0.2126 * Double(colour.linearRed) + 0.7152 * Double(colour.linearGreen) + 0.0722 * Double(colour.linearBlue)
        }
        let lighter = max(luminance(first), luminance(second))
        let darker = min(luminance(first), luminance(second))
        return (lighter + 0.05) / (darker + 0.05)
    }
}

#if os(iOS)
/// The text size of the hosted header, which the test changes.
@MainActor
@Observable
private final class TextSizeSwitch {
    var value: DynamicTypeSize = .large
}

/// The header with words and a way to start, in the text size of the switch.
private struct HeaderInSize: View {
    let size: TextSizeSwitch

    var body: some View {
        FirstRunHeader {
            Text(verbatim: "Welcome")
        } choices: {
            Text(verbatim: "A way to start")
        }
        .environment(\.dynamicTypeSize, size.value)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// The header in a light window of the test's own, kept across the changes of text size.
@MainActor
private struct HeaderScreen {
    let window: UIWindow
    let host: UIHostingController<HeaderInSize>

    init(size: TextSizeSwitch) throws {
        host = UIHostingController(rootView: HeaderInSize(size: size))
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.showForTheTest()
    }

    /// The orange of the covers once their fan has stopped: three pictures in a row that show the same, with at least
    /// `least` pixels. A picture taken after a set time once showed the fan half way. A fan that never opens gives the
    /// last picture after ten seconds.
    func orangePixelsAtRest(atLeast least: Int) -> Int {
        let deadline = Date().addingTimeInterval(10)
        var last = orangePixels()
        var same = 1
        while (same < 3 || last < least) && Date() < deadline {
            settle(seconds: 0.1)
            let now = orangePixels()
            same = now == last ? same + 1 : 1
            last = now
        }
        return last
    }

    /// Lets the window lay out and draw what changed, for as long as an animation of the change may take.
    func settle(seconds: TimeInterval) {
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    /// The pixels in the orange of the cover that lies under the others: none while the covers lie on one another.
    func orangePixels() -> Int {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            host.view.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        guard let cg = image.cgImage else { return 0 }
        var data = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        guard let context = CGContext(
            data: &data, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return 0 }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        // The orange tile is #DB6700: strong red, half green, no blue.
        return stride(from: 0, to: data.count, by: 4).filter { index in
            data[index] > 190 && (80...130).contains(data[index + 1]) && data[index + 2] < 40
        }.count
    }
}
#endif
