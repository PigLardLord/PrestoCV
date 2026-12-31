#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

@Suite("QuietCapsuleButton: its words are read whole at every text size", .keyboardToItself)
@MainActor
struct QuietCapsuleButtonTests {
    /// The narrowest iPhone, and the same one with its display zoomed
    private nonisolated static let screens: [CGFloat] = [375, 320]

    /// The width the button has on the screen: the whole card at the accessibility sizes, where the two buttons stand
    /// one under the other, and half of it at the others
    private static func width(at textSize: DynamicTypeSize, on screen: CGFloat = 375) -> CGFloat {
        let card = screen - Spacing.medium * 4
        return textSize.isAccessibilitySize ? card : (card - Spacing.small) / 2
    }

    private func button(_ words: String, symbol: Symbol = .export) -> QuietCapsuleButton {
        let title = LocalizedStringResource(stringLiteral: words)
        return QuietCapsuleButton(title, symbol: symbol, label: title) {}
    }

    private func height(of words: String, at textSize: DynamicTypeSize, on screen: CGFloat) throws -> CGFloat {
        try laidOutSize(of: button(words), at: textSize, width: Self.width(at: textSize, on: screen)).height
    }

    /// The pixels of the button, drawn by Core Graphics into a context of the test's own, at one pixel a point
    private func picture(of words: String, symbol: Symbol, at textSize: DynamicTypeSize) throws -> [UInt8] {
        let view = button(words, symbol: symbol).frame(width: Self.width(at: textSize)).dynamicTypeSize(textSize)
        var pixels: [UInt8] = []
        ImageRenderer(content: view).render(rasterizationScale: 1) { size, render in
            guard let context = CGContext(
                data: nil, width: Int(size.width.rounded(.up)), height: Int(size.height.rounded(.up)),
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            render(context)
            guard let data = context.data else { return }
            pixels = Array(UnsafeRawBufferPointer(start: data, count: context.bytesPerRow * context.height))
        }
        try #require(pixels.contains { $0 != 0 }, "The button is drawn")
        return pixels
    }

    /// The smaller sizes prove nothing: two of their lines are no taller than the tap target
    @Test(
        "A long word stands on one line, no taller than a letter, up to the largest text",
        arguments: ["exportieren", "Duplizieren", "Bearbeiten", "Dupliquer", "Duplicate", "Exportar"],
        [DynamicTypeSize.xxLarge, .xxxLarge, .accessibility1, .accessibility3, .accessibility5]
    )
    func longWordStaysWhole(word: String, textSize: DynamicTypeSize) throws {
        for screen in Self.screens {
            let long = try height(of: word, at: textSize, on: screen)
            let letter = try height(of: "I", at: textSize, on: screen)

            #expect(long <= letter, "\(word) at \(textSize), \(screen) points")
        }
    }

    /// The card of the CVs is a row of a list, and a list dresses some views in its own way: a `Label` there breaks the
    /// words that it keeps whole anywhere else.
    @Test(
        "In a row of a list too, a long word stands on one line, no taller than a letter",
        arguments: [DynamicTypeSize.xxLarge, .xxxLarge, .accessibility5], screens
    )
    func longWordStaysWholeInAList(textSize: DynamicTypeSize, screen: CGFloat) async throws {
        let letter = "I"
        let words = ["exportieren", "Bearbeiten", "Duplizieren", "Dupliquer", "Exporter", "Exportar", "Modifica"]
        let heights = Heights()
        let list = List {
            ForEach([letter] + words, id: \.self) { word in
                button(word)
                    .frame(width: Self.width(at: textSize, on: screen))
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.ofWord[word] = $0 }
            }
        }
        .dynamicTypeSize(textSize)

        try await ScreenInProcess.show(list, in: ScreenShape(width: screen)) { shown in
            try await shown.wait("Every button is laid out") { heights.ofWord.count == words.count + 1 }
            let oneLine = try #require(heights.ofWord[letter])
            for word in words {
                let height = try #require(heights.ofWord[word])
                #expect(height <= oneLine, "\(word) at \(textSize), \(screen) points")
            }
        }
    }

    @Test(
        "Over the default size, in a list, a title on two lines keeps a little room above and under it, one line none",
        arguments: [
            (DynamicTypeSize.large, CGFloat(0)), (.xxLarge, Spacing.small), (.xxxLarge, Spacing.small),
            (.accessibility5, Spacing.small),
        ]
    )
    func roomAroundTwoLines(textSize: DynamicTypeSize, room: CGFloat) async throws {
        let titles = ["I", "I\nI"]
        let heights = Heights()
        let list = List {
            ForEach(titles, id: \.self) { title in
                button(title)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.ofWord[title] = $0 }
                Text(verbatim: title)
                    .font(.groupLabel)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.ofText[title] = $0 }
            }
        }
        .dynamicTypeSize(textSize)

        try await ScreenInProcess.show(list) { shown in
            try await shown.wait("Every title is laid out") {
                heights.ofWord.count == titles.count && heights.ofText.count == titles.count
            }
            for (title, margin) in zip(titles, [0, room]) {
                let text = try #require(heights.ofText[title])
                let button = try #require(heights.ofWord[title])
                let expected = max(TapTarget.minimumHeight, text + 2 * margin)
                #expect(abs(button - expected) < 1, "\(title.count) characters at \(textSize)")
            }
        }
    }

    /// How tall each button of a list is, as the list lays it out
    private final class Heights {
        var ofWord: [String: CGFloat] = [:]
        /// How tall each title is as a text of its own, with no button around it
        var ofText: [String: CGFloat] = [:]
    }

    @Test("The symbol stands beside the words at the regular sizes, and leaves them the room at the accessibility ones")
    func symbolGivesWay() throws {
        for textSize in [DynamicTypeSize.large, .xxxLarge] {
            let share = try picture(of: "PDF", symbol: .export, at: textSize)
            let edit = try picture(of: "PDF", symbol: .edit, at: textSize)
            #expect(share != edit, "\(textSize)")
        }
        for textSize in [DynamicTypeSize.accessibility1, .accessibility5] {
            let share = try picture(of: "PDF", symbol: .export, at: textSize)
            let edit = try picture(of: "PDF", symbol: .edit, at: textSize)
            #expect(share == edit, "\(textSize)")
        }
    }
}
#endif
