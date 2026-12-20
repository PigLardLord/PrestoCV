import Foundation
import Testing
import TradeCVs
import TradeCVsBundled

/// The app lists the trades of a market and opens one, from the forms that ship as resources: one folder per market, one
/// file per trade (#866).
@Suite("The bundled trade forms")
struct BundledTradeFormsTests {
    @Test("A market with no folder has an empty list of trades")
    func missingMarket() async throws {
        let folder = try FormsFolder().form("cook", market: "it-IT")
        let list = await BundledTradeForms(root: folder.root).trades(in: .france)
        #expect(list.trades.isEmpty)
        #expect(list.unreadable.isEmpty)
    }

    @Test("The trades of a market are listed by id, with the names and aliases their forms carry")
    func listsTrades() async throws {
        let folder = try FormsFolder()
            .form("maintenance-technician", shown: "Manutentore/trice", aliases: ["tecnico manutentore"])
            .form("cook", shown: "Cuoco/a", aliases: ["chef", "aiuto cuoco"])
        let list = await BundledTradeForms(root: folder.root).trades(in: .italy)
        #expect(list.trades.map(\.id) == ["cook", "maintenance-technician"])
        #expect(list.trades.map(\.names.shown) == ["Cuoco/a", "Manutentore/trice"])
        #expect(list.trades.first?.names.aliases == ["chef", "aiuto cuoco"])
        #expect(list.trades.allSatisfy { $0.market == .italy })
        #expect(list.unreadable.isEmpty)
    }

    @Test("Only the trades of the market asked for are listed")
    func oneMarket() async throws {
        let folder = try FormsFolder().form("cook", market: "it-IT").form("cuisinier", market: "fr-FR", shown: "Cuisinier/ère")
        let forms = BundledTradeForms(root: folder.root)
        #expect(await forms.trades(in: .france).trades.map(\.id) == ["cuisinier"])
        #expect(await forms.trades(in: .italy).trades.map(\.id) == ["cook"])
    }

    @Test("A form that cannot be read is named by a typed error, and the other trades still list")
    func unreadableFormDoesNotHideOthers() async throws {
        let folder = try FormsFolder().form("cook").write("it-IT/broken.json", "{ not json")
        let list = await BundledTradeForms(root: folder.root).trades(in: .italy)
        #expect(list.trades.map(\.id) == ["cook"])
        let error = try #require(list.unreadable.first)
        #expect(list.unreadable.count == 1)
        #expect(error.file == "it-IT/broken.json")
        guard case .invalid = error.reason else {
            Issue.record("expected an invalid form, got \(error.reason)")
            return
        }
    }

    @Test("A form of another trade than its file's name, or of another market than its folder's, is refused")
    func mismatchedForms() async throws {
        let folder = try FormsFolder()
            .write("it-IT/cook.json", FormFixture.json(trade: "baker"))
            .write("it-IT/baker.json", FormFixture.json(trade: "baker", market: "fr-FR"))
        let list = await BundledTradeForms(root: folder.root).trades(in: .italy)
        #expect(list.trades.isEmpty)
        let reasons = Dictionary(uniqueKeysWithValues: list.unreadable.map { ($0.file, $0.reason) })
        #expect(reasons["it-IT/cook.json"] == .wrongTrade(found: "baker"))
        #expect(reasons["it-IT/baker.json"] == .wrongMarket(found: .france))
    }

    @Test("A file that is not a form, and a folder, in a market's folder are left alone")
    func otherFilesIgnored() async throws {
        let folder = try FormsFolder().form("cook").write("it-IT/notes.md", "notes").write("it-IT/old/cook.json", "{}")
        let list = await BundledTradeForms(root: folder.root).trades(in: .italy)
        #expect(list.trades.map(\.id) == ["cook"])
        #expect(list.unreadable.isEmpty)
    }

    @Test("The form of a trade is opened by its id and its market")
    func opensForm() async throws {
        let folder = try FormsFolder().form("cook", flags: ["haccp"])
        let form = try await BundledTradeForms(root: folder.root).form(of: "cook", in: .italy)
        #expect(form.trade == "cook")
        #expect(form.market == .italy)
        #expect(form.vocabulary.flags == ["haccp"])
    }

    @Test("A trade the market has no form of, and an unreadable form, are typed errors that name the file")
    func openingFails() async throws {
        let folder = try FormsFolder().write("it-IT/broken.json", "[]")
        let forms = BundledTradeForms(root: folder.root)
        await #expect(throws: BundledFormError(file: "it-IT/baker.json", reason: .missing)) {
            try await forms.form(of: "baker", in: .italy)
        }
        do {
            _ = try await forms.form(of: "broken", in: .italy)
            Issue.record("a broken form opened")
        } catch {
            #expect(error.file == "it-IT/broken.json")
        }
    }

    @Test("A trade id that is a path cannot reach a file outside the market's folder")
    func idIsNotAPath() async throws {
        let folder = try FormsFolder().form("cook", market: "fr-FR").form("cook")
        let forms = BundledTradeForms(root: folder.root)
        for id in ["../fr-FR/cook", "a/b", ".."] {
            do {
                _ = try await forms.form(of: id, in: .italy)
                Issue.record("\(id) opened a file")
            } catch {
                #expect(error.reason == .missing)
            }
        }
    }

    @Test("A folder of forms that is not there at all is reported, not read as no trades")
    func missingRoot() async throws {
        let folder = try FormsFolder()
        let forms = BundledTradeForms(root: folder.root.appendingPathComponent("nowhere"))
        let list = await forms.trades(in: .italy)
        #expect(list.trades.isEmpty)
        #expect(list.unreadable.map(\.file) == ["nowhere"])
        #expect((await forms.rawForms()).unreadable.count == 1, "said once, not once for each market")
    }

    @Test("The bundled resources read: no form of the release fails to open")
    func releaseResourcesRead() async {
        let forms = BundledTradeForms()
        for market in Market.allCases {
            let list = await forms.trades(in: market)
            #expect(list.unreadable.isEmpty, "\(market.rawValue): \(list.unreadable)")
        }
    }

    @Test("Listing from the main actor works: the reading is off it")
    @MainActor
    func fromMainActor() async throws {
        let folder = try FormsFolder().form("cook")
        let list = await BundledTradeForms(root: folder.root).trades(in: .italy)
        #expect(list.trades.map(\.id) == ["cook"])
    }
}
