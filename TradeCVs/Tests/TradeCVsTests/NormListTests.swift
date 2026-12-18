import Foundation
import Testing
import TradeCVs

/// The norm lists as files: an entry names its official page, and a list that is wrong is refused when it is read.
@Suite("Norm lists")
struct NormListTests {
    /// A list of two entries, with the given pieces replaced.
    /// A list of two entries, the first with a short name, with the given pieces replaced.
    private static func list(
        date: String = "2026-12-01", firstID: String = "N-1", firstTitle: String = "Posa di piastrelle",
        firstURL: String = "https://example.org/n-1", firstName: String = "Norma N-1", secondID: String = "N-2"
    ) -> Data {
        Data("""
            {"market": "it-IT", "list": "elenco-prova", "date": "\(date)",
             "entries": [{"id": "\(firstID)", "title": "\(firstTitle)", "url": "\(firstURL)", "name": "\(firstName)"},
                         {"id": "\(secondID)", "title": "Fliesenlegen", "url": "https://example.org/n-2"}]}
            """.utf8)
    }

    @Test("A list whose entries all have an https address, a title and a real day decodes, a short name where given")
    func decodesAGoodList() throws {
        let decoded = try NormList.decoded(from: Self.list())

        #expect(decoded.entries.map(\.id) == ["N-1", "N-2"])
        #expect(decoded.entries.map(\.url) == ["https://example.org/n-1", "https://example.org/n-2"])
        #expect(decoded.entries.map(\.name) == ["Norma N-1", nil])
    }

    @Test("A blank short name is refused, with the path of the field")
    func refusesABlankName() {
        let error = #expect(throws: FormError.self) { try NormList.decoded(from: Self.list(firstName: " ")) }

        #expect(error?.path == "entries[0].name")
    }

    @Test("An entry with no address is refused, with the path of the field")
    func refusesAMissingAddress() {
        let json = Data(#"{"market": "it-IT", "list": "l", "date": "2026-12-01", "entries": [{"id": "N-1", "title": "T"}]}"#.utf8)

        let error = #expect(throws: FormError.self) { try NormList.decoded(from: json) }
        #expect(error?.path == "entries[0].url")
        #expect(error?.reason == "the field is missing")
    }

    @Test("An address that is not https is refused, with the path of the field")
    func refusesAnAddressThatIsNotHTTPS() {
        let error = #expect(throws: FormError.self) { try NormList.decoded(from: Self.list(firstURL: "http://example.org/n-1")) }

        #expect(error?.path == "entries[0].url")
        #expect(error?.reason == "the address must start with https://")
    }

    @Test("An id that a list repeats is refused, with the path of the second entry")
    func refusesARepeatedID() {
        let error = #expect(throws: FormError.self) { try NormList.decoded(from: Self.list(secondID: "N-1")) }

        #expect(error?.path == "entries[1].id")
        #expect(error?.reason == "the id repeats the id of entries[0]")
    }

    @Test("An empty title is refused, with the path of the field")
    func refusesAnEmptyTitle() {
        let error = #expect(throws: FormError.self) { try NormList.decoded(from: Self.list(firstTitle: "  ")) }

        #expect(error?.path == "entries[0].title")
        #expect(error?.reason == "the title is empty")
    }

    @Test("A date that is not a real day written yyyy-mm-dd is refused, with the path of the field")
    func refusesAWrongDate() {
        for date in ["2026-02-30", "1/12/2026", "2026-12-1", "2026-13-01", ""] {
            let error = #expect(throws: FormError.self) { try NormList.decoded(from: Self.list(date: date)) }

            #expect(error?.path == "date", "\(date)")
            #expect(error?.reason == "the date must be a day written yyyy-mm-dd", "\(date)")
        }
    }

    @Test("A norm that is off the list is still found, whatever the entries carry")
    func stillFindsANormOffTheList() throws {
        let list = try NormList.decoded(from: Self.list())
        let cv = CheckSample.cv(norms: [TradeFixtures.norm("N-9", "Posa di mosaici", name: "Norma N-9")])

        #expect(faults(of: cv, norms: [list]).map(\.kind) == [.normNotOnList])
    }
}
