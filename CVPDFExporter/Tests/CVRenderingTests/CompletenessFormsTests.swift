import Testing
@testable import CVRendering

/// What a whole PDF reads back as, when a design changes a text's letters.
@Suite("Completeness · capitals of a design")
struct CompletenessCapitalsTests {
    @Test("a text printed in capitals by the design is there, also when a letter has no capital of its own",
          arguments: [("Karl Weiß", "KARL WEISS"), ("Straßenbau", "STRASSENBAU"), ("ﬁtter", "FITTER"), ("Weiß", "Weiß"), ("José", "JOSÉ")])
    func capitals(document: String, pdf: String) {
        #expect(DocumentCompleteness.missing(in: "Before \(pdf) after", expected: [document]) == [])
    }

    @Test("a letter that is lost is still missed", arguments: ["KARL WEIS", "KARL WEI", "KARL WEIB"])
    func lost(pdf: String) {
        #expect(DocumentCompleteness.missing(in: pdf, expected: ["Karl Weiß"]) == ["Karl Weiß"])
    }
}
