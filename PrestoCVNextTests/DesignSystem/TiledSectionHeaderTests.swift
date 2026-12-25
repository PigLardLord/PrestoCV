#if os(iOS)
import SwiftUI
import Testing
@testable import PrestoCV

@Suite("TiledSectionHeader: a title of one long word never breaks at the largest text")
@MainActor
struct TiledSectionHeaderTests {
    /// The width of a section's header in the form of an iPhone, between the margins of the form.
    private let width: CGFloat = 330

    private func header(_ title: String) -> TiledSectionHeader {
        TiledSectionHeader(
            LocalizedStringResource(stringLiteral: title), symbol: .experienceSection, colour: .azure,
            count: (number: 12, words: LocalizedStringResource(stringLiteral: "12 entries"))
        )
    }

    private func line(_ word: String, at textSize: DynamicTypeSize) throws -> CGSize {
        try laidOutSize(of: Text(verbatim: word).font(.sectionTitle).fixedSize(), at: textSize, width: width)
    }

    @Test(
        "At the largest text a title of one word takes one line under the tile, at the largest size at which it fits",
        arguments: ["Berufserfahrung", "Certifications", "Formazione", "Competências"]
    )
    func longWordStaysWhole(title: String) throws {
        let sizes = WordFit.sizes(upTo: .accessibility5)
        let fitting = try #require(try sizes.first { try line(title, at: $0).width <= width }, "The word fits at some size")

        let tall = try laidOutSize(of: header(title), at: .accessibility5, width: width).height
        let short = try laidOutSize(of: header("I"), at: .accessibility5, width: width).height

        let difference = try line("I", at: .accessibility5).height - line(title, at: fitting).height
        #expect(abs(short - tall - difference) <= 1, "\(title) at \(fitting): \(tall) points tall, \(short) for one letter")
    }

    @Test("At the regular sizes the title stands beside the tile, on one line")
    func regularSizesKeepOneLine() throws {
        for textSize in [DynamicTypeSize.large, .xxxLarge] {
            let long = try laidOutSize(of: header("Berufserfahrung"), at: textSize, width: width).height
            let short = try laidOutSize(of: header("I"), at: textSize, width: width).height
            #expect(long == short, "\(textSize)")
        }
    }
}
#endif
