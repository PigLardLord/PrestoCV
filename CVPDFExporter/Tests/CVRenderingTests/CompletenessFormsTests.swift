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

/// Beside a date, a name that wraps is read back with the date in its middle: a reader takes the line, then its date, then
/// the rest of the name (#469).
@Suite("Completeness · a wrapped name beside its date")
struct CompletenessInterruptedNameTests {
    @Test("the name is there, its date between two of its lines", arguments: [
        "S040 Safety\n2008\ncourse\nBoard",                        // as PDFKit read it on the Mac
        "S040 Safety 2008\ncourse\nBoard",
        "S040\n2008\nSafety\ncourse\nBoard",
        "Board\nS040 Safety\n2008\ncourse",
    ])
    func interrupted(pdf: String) {
        #expect(DocumentCompleteness.missing(in: pdf, expected: ["S040 Safety course", "2008", "Board"]) == [])
    }

    @Test("two names are interrupted, one after the other")
    func twice() {
        let pdf = "First aid\n2008\ncourse\nBoard\nWork at\n03/2019 – Present\nheight, basics\nBoard"
        let nodes = ["First aid course", "2008", "Board", "Work at height, basics", "03/2019 – Present", "Board"]
        #expect(DocumentCompleteness.missing(in: pdf, expected: nodes) == [])
    }

    @Test("a name whose rest is lost, belongs to another text, or stands further away is missed", arguments: [
        ("S040 Safety\n2008\nBoard", ["S040 Safety course", "2008", "Board"]),
        ("S040 Safety\n2008\ncourse\nBoard", ["S040 Safety course", "2008", "course", "Board"]),
        ("S040 Safety\n2008\ncoursework\nBoard", ["S040 Safety course", "2008", "Board"]),
        ("S040 Safety\n2008\nBoard\nBerlin\nGerman\ncourse", ["S040 Safety course", "2008", "Board", "Berlin", "German"]),
        ("course\n2008\nS040 Safety\nBoard", ["S040 Safety course", "2008", "Board"]),
    ])
    func lost(pdf: String, nodes: [String]) {
        #expect(!DocumentCompleteness.missing(in: pdf, expected: nodes).isEmpty)
    }

    /// Both sides are in the one form of the check (ADR 0051): a reader gives back other characters for some of the words.
    @Test("a name with a sign, or read back as other characters, is there too", arguments: [
        ("Corso 工 notturno", "Corso\n2008\n⼯ notturno\nEnte"),
        ("✔ Corso di notte", "\u{FFFC} Corso\n2008\ndi notte\nEnte"),
        ("Corso Straßenbau notturno", "CORSO\n2008\nSTRASSENBAU NOTTURNO\nEnte"),
    ])
    func otherCharacters(name: String, pdf: String) {
        #expect(DocumentCompleteness.missing(in: pdf, expected: [name, "2008", "Ente"]) == [])
        let lost = pdf.replacing("\u{FFFC} ", with: "").replacing("notturno", with: "").replacing("NOTTURNO", with: "")
        #expect(DocumentCompleteness.missing(in: lost, expected: [name, "2008", "Ente"]) == [name])
    }

    @Test("the second search has only what the first one left of the budgets")
    func budget() {
        let nodes = ["S040 Safety course", "2008", "Board"], pdf = "S040 Safety\n2008\ncourse\nBoard"
        let whole = DocumentCompleteness.report(in: pdf, expected: nodes)
        #expect(whole.missing == [] && whole.steps > 0)
        #expect(!DocumentCompleteness.report(in: pdf, expected: nodes, stepBudget: whole.steps - 1).missing.isEmpty)
    }
}
