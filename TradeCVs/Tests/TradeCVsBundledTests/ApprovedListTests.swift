import Foundation
import Testing
import TradeCVs
import TradeCVsBundled

/// A trade's CV goes into the app only after the owner has read and approved it: the approved list holds the file's
/// SHA-256, and a form that is not on it, or has changed since, fails here (#866).
@Suite("The approved list")
struct ApprovedListTests {
    func form(_ trade: String, market: Market = .italy, shown: String = "Cuoco/a") -> RawForm {
        RawForm(market: market, trade: trade, data: FormFixture.json(trade: trade, market: market.rawValue, shown: shown))
    }

    func entry(_ form: RawForm, sha256: String? = nil, date: String = "2026-12-20", givenAt: String = "issue #507, comment of the owner") -> ApprovedList.Entry {
        ApprovedList.Entry(
            market: form.market.rawValue, trade: form.trade, sha256: sha256 ?? SHA256.hex(form.data), date: date, givenAt: givenAt)
    }

    @Test("A form on the list with the hash of its file, and nothing else, passes")
    func approvedFormPasses() {
        let cook = form("cook")
        let baker = form("baker", market: .france)
        let list = ApprovedList(approved: [entry(cook), entry(baker)])
        #expect(ApprovedCheck.problems(forms: [cook, baker], list: list).isEmpty)
    }

    @Test("A bundled form with no entry fails, and names its file")
    func formWithoutEntry() {
        let cook = form("cook")
        let problems = ApprovedCheck.problems(forms: [cook, form("baker")], list: ApprovedList(approved: [entry(cook)]))
        #expect(problems == [.notApproved(file: "it-IT/baker.json")])
    }

    @Test("A form whose file changed after the owner's yes fails, even by one byte")
    func changedForm() {
        let cook = form("cook")
        let approved = entry(cook)
        let edited = RawForm(market: .italy, trade: "cook", data: cook.data + Data("\n".utf8))
        let problems = ApprovedCheck.problems(forms: [edited], list: ApprovedList(approved: [approved]))
        #expect(problems == [.changedSinceApproval(file: "it-IT/cook.json", approved: approved.sha256, found: SHA256.hex(edited.data))])
    }

    @Test("An entry with no form fails, and so does a form of another market than the entry's")
    func entryWithoutForm() {
        let cook = form("cook")
        let french = form("cook", market: .france)
        let problems = ApprovedCheck.problems(forms: [french], list: ApprovedList(approved: [entry(cook)]))
        #expect(problems == [.notApproved(file: "fr-FR/cook.json"), .noForm(file: "it-IT/cook.json")])
    }

    @Test("A file approved twice fails")
    func entryTwice() {
        let cook = form("cook")
        let problems = ApprovedCheck.problems(forms: [cook], list: ApprovedList(approved: [entry(cook), entry(cook)]))
        #expect(problems == [.twice(file: "it-IT/cook.json")])
    }

    @Test("An entry with a hash that is not a SHA-256, a date that is not a day or no place of the yes fails", arguments: [
        (field: "sha256", sha256: "ABC", date: "2026-12-20", givenAt: "issue #507"),
        (field: "sha256", sha256: String(repeating: "G", count: 64), date: "2026-12-20", givenAt: "issue #507"),
        (field: "date", sha256: nil, date: "2026-02-30", givenAt: "issue #507"),
        (field: "date", sha256: nil, date: "20/12/2026", givenAt: "issue #507"),
        (field: "givenAt", sha256: nil, date: "2026-12-20", givenAt: "  "),
    ])
    func incompleteEntry(field: String, sha256: String?, date: String, givenAt: String) {
        let cook = form("cook")
        let list = ApprovedList(approved: [entry(cook, sha256: sha256, date: date, givenAt: givenAt)])
        #expect(ApprovedCheck.problems(forms: [cook], list: list).contains(.incomplete(file: "it-IT/cook.json", field: field)))
    }

    @Test("The list is read from its file")
    func readsList() throws {
        let text = """
            {"approved": [{"market": "it-IT", "trade": "cook", "sha256": "\(String(repeating: "a", count: 64))",
                           "date": "2026-12-20", "givenAt": "issue #507"}]}
            """
        let list = try ApprovedList.decoded(from: Data(text.utf8))
        #expect(list.approved.map(\.file) == ["it-IT/cook.json"])
        #expect(throws: DecodingError.self) { try ApprovedList.decoded(from: Data(#"{"approved": [{"market": "it-IT"}]}"#.utf8)) }
    }

    // MARK: The bundled forms

    @Test("Every form the app bundles is on the approved list with its hash, and every entry has its form")
    func bundledFormsAreApproved() async throws {
        let forms = BundledTradeForms()
        let listing = await forms.rawForms()
        #expect(listing.unreadable.isEmpty, "\(listing.unreadable)")
        let list = try ApprovedList.decoded(from: Data(contentsOf: forms.root.appendingPathComponent("approved.json")))
        let problems = ApprovedCheck.problems(forms: listing.forms, list: list)
        #expect(problems.isEmpty, "\(problems.map(\.description))")
    }

    @Test("Every folder of the forms is a market's: a form in any other folder would never be listed, nor approved")
    func foldersAreMarkets() throws {
        let root = BundledTradeForms().root
        let folders = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        for folder in folders {
            #expect(Market(rawValue: folder.lastPathComponent) != nil, "\(folder.lastPathComponent) is not a market")
        }
    }
}

@Suite("SHA-256")
struct SHA256Tests {
    /// The standard vectors, with lengths of 32 bytes and more (the length field then takes two bytes) and two blocks.
    @Test("SHA-256 is the standard one", arguments: [
        ("", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
        ("abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
        (String(repeating: "a", count: 55), "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318"),
        ("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"),
        (String(repeating: "a", count: 1000), "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3"),
    ])
    func sha256(text: String, hex: String) {
        #expect(SHA256.hex(Data(text.utf8)) == hex, "\(text.utf8.count) bytes")
    }
}
