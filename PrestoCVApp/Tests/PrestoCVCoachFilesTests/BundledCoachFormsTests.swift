import DiagnosticLoggingTestSupport
import Foundation
import PrestoCVCoachFiles
import PrestoCVDomain
import PrestoCVWorkflowPorts
import Testing
import TradeCVs
import TradeCVsBundled

/// A folder of forms laid out as the bundle's, `<market>/<trade>.json`, in the temporary folder.
private struct FormsFolder {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("coach-forms-\(UUID().uuidString)",
                                                                             isDirectory: true)

    /// A form of `trade` with one summary sentence for each band.
    static func form(_ trade: String, shown: String) -> Data {
        let band = { (name: String) in
            #"{"band": "\#(name)", "sentences": [{"id": "s-\#(name)", "forms": [{"neutral": "Lavora da anni"}], "#
                + #""requires": [], "origin": "written", "source": "pilot"}]}"#
        }
        return Data("""
            {"schemaVersion": 2, "trade": "\(trade)", "market": "it-IT", "language": "it",
             "names": {"shown": "\(shown)", "aliases": []},
             "vocabulary": {"acronyms": [], "slots": [], "flags": [], "roles": [], "employerTypes": []},
             "summary": [\(band("junior")), \(band("experienced")), \(band("senior"))],
             "roles": [], "skills": [], "norms": [],
             "provenance": {"promptVersion": "p1", "date": "2026-12-07", "inputsHash": "abc"}}
            """.utf8)
    }

    func write(_ name: String, _ data: Data) throws {
        let file = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
    }

    func remove() { try? FileManager.default.removeItem(at: root) }
}

@Suite("The trades' forms the coach reads: those of the bundle, named by their hash (#874)")
struct BundledCoachFormsTests {
    @Test("The trades of a market are those whose form reads; a form that does not read is logged by count")
    func trades() async throws {
        let folder = FormsFolder()
        defer { folder.remove() }
        try folder.write("it-IT/cook.json", FormsFolder.form("cook", shown: "Cuoco/a"))
        try folder.write("it-IT/broken.json", Data("[]".utf8))
        let logger = RecordingLogger()
        let forms = BundledCoachForms(forms: BundledTradeForms(root: folder.root), logger: logger)
        #expect(await forms.trades(in: .italy).map(\.trade) == ["cook"])
        #expect(await forms.trades(in: .france).isEmpty)
        #expect(logger.entry("coach.forms.unreadable")?.fields.first?.value == .count(1))
    }

    @Test("A form opens with the SHA-256 of its file as its hash; a missing form and one that does not read are typed")
    func form() async throws {
        let folder = FormsFolder()
        defer { folder.remove() }
        let data = FormsFolder.form("cook", shown: "Cuoco/a")
        try folder.write("it-IT/cook.json", data)
        try folder.write("it-IT/broken.json", Data("[]".utf8))
        let forms = BundledCoachForms(forms: BundledTradeForms(root: folder.root), logger: RecordingLogger())
        let cook = try await forms.form(of: "cook", in: .italy)
        #expect(cook.cv.trade == "cook")
        #expect(cook.hash == FormHash(SHA256.hex(data)))
        await #expect(throws: TradeFormFailure.missing) { try await forms.form(of: "baker", in: .italy) }
        await #expect(throws: TradeFormFailure.missing) { try await forms.form(of: "cook", in: .france) }
        await #expect(throws: TradeFormFailure.unreadable) { try await forms.form(of: "broken", in: .italy) }
    }
}
