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

    @Test("An entry of a market's folder that is not a lowercase .json file is reported, with the reason, and the forms still list", arguments: [
        ("it-IT/cook.JSON", "name"),
        ("it-IT/cook.json.bak", "name"),
        ("it-IT/notes.md", "name"),
        ("it-IT/old/cook.json", "folder"),
    ])
    func otherEntriesReported(name: String, why: String) async throws {
        let folder = try FormsFolder().form("baker").write(name, "{}")
        let forms = BundledTradeForms(root: folder.root)
        let list = await forms.trades(in: .italy)
        #expect(list.trades.map(\.id) == ["baker"])
        let listing = await forms.rawForms()
        #expect(listing.forms.map(\.trade) == ["baker"])
        let entry = name.split(separator: "/").prefix(2).joined(separator: "/")
        #expect(listing.unreadable.map(\.file) == [entry], "\(listing.unreadable)")
        guard case .unreadable(let reason) = listing.unreadable.first?.reason else {
            Issue.record("expected an unreadable entry")
            return
        }
        #expect(reason.hasPrefix("not a form"), "\(reason)")
    }

    @Test("A folder named like a form is reported as not a form")
    func folderNamedLikeForm() async throws {
        let folder = try FormsFolder().form("baker").write("it-IT/cook.json/inner.txt", "x")
        let listing = await BundledTradeForms(root: folder.root).rawForms()
        #expect(listing.forms.map(\.trade) == ["baker"])
        #expect(listing.unreadable.map(\.file) == ["it-IT/cook.json"])
    }

    @Test("A folder of the forms' root that is not a market's, in any case, is reported; README.md and approved.json are allowed")
    func rootEntries() async throws {
        let folder = try FormsFolder().form("cook").write("README.md", "r").write("approved.json", "{}")
            .write("extra.json", "{}").write("xx-XX/cook.json", "{}")
        let listing = await BundledTradeForms(root: folder.root).rawForms()
        #expect(listing.forms.map(\.file) == ["it-IT/cook.json"])
        #expect(listing.unreadable.map(\.file) == ["extra.json", "xx-XX"], "\(listing.unreadable)")
        guard case .unreadable(let reason) = listing.unreadable.first(where: { $0.file == "xx-XX" })?.reason else {
            Issue.record("expected an unreadable entry")
            return
        }
        #expect(reason.contains("not a market folder"), "\(reason)")
    }

    // Alone in its own folder: on a Mac's disk, which ignores case, `it-it` and `it-IT` are one folder, so a test that
    // wrote both would see only one of them there and pass on Linux alone.
    @Test("A market folder named in the wrong case is reported on every disk, whether the disk ignores case or not")
    func wrongCaseMarketFolder() async throws {
        let folder = try FormsFolder().write("it-it/cook.json", FormFixture.json(trade: "cook"))
        let listing = await BundledTradeForms(root: folder.root).rawForms()
        #expect(listing.unreadable.map(\.file).contains("it-it"), "\(listing.unreadable)")
    }

    @Test("A Finder .DS_Store file, in the root or in a market folder, is neither a form nor reported")
    func finderFilesAreIgnored() async throws {
        let folder = try FormsFolder().form("cook").write(".DS_Store", "x").write("it-IT/.DS_Store", "x")
        let listing = await BundledTradeForms(root: folder.root).rawForms()
        #expect(listing.forms.map(\.file) == ["it-IT/cook.json"])
        #expect(listing.unreadable.isEmpty, "\(listing.unreadable)")
    }

    @Test("The form of a trade is opened by its id and its market")
    func opensForm() async throws {
        let folder = try FormsFolder().form("cook", flags: ["haccp"])
        let form = try await BundledTradeForms(root: folder.root).form(of: "cook", in: .italy)
        #expect(form.trade == "cook")
        #expect(form.market == .italy)
        #expect(form.vocabulary.flags == ["haccp"])
    }

    @Test("A form opened with its hash carries the SHA-256 of its file's bytes, the name of the form of its lines")
    func opensHashedForm() async throws {
        let data = FormFixture.json(trade: "cook", flags: ["haccp"])
        let folder = try FormsFolder().write("it-IT/cook.json", data).write("it-IT/baker.json", "[]")
        let forms = BundledTradeForms(root: folder.root)
        let hashed = try await forms.hashedForm(of: "cook", in: .italy)
        #expect(hashed.form == (try await forms.form(of: "cook", in: .italy)))
        #expect(hashed.sha256 == SHA256.hex(data))
        #expect(hashed.sha256.count == 64)
        await #expect(throws: BundledFormError(file: "it-IT/pastry-cook.json", reason: .missing)) {
            try await forms.hashedForm(of: "pastry-cook", in: .italy)
        }
        await #expect(throws: BundledFormError.self) { try await forms.hashedForm(of: "baker", in: .italy) }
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

    /// The mode each entry gets, and the file the listing then names; a listing of nothing would hide the fault.
    @Test("A form, a market's folder or a root the system refuses to read is reported by name, the rest lists",
          .enabled(if: geteuid() != 0, "the superuser reads any file"), arguments: [
              ("it-IT/cook.json", 0o000, "it-IT/cook.json", ["baker", "cuisinier"]),
              ("it-IT", 0o300, "it-IT", ["cuisinier"]),
              ("", 0o300, "Forms", ["baker", "cook", "cuisinier"]),
          ])
    func refusedBySystem(entry: String, mode: Int, reported: String, listed: [String]) async throws {
        let folder = try FormsFolder().form("cook").form("baker").form("cuisinier", market: "fr-FR")
        let path = folder.root.appendingPathComponent(entry).path
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: path)

        let listing = await BundledTradeForms(root: folder.root).rawForms()
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path)

        #expect(listing.forms.map(\.trade).sorted() == listed)
        #expect(listing.unreadable.map(\.file) == [reported])
        guard case .unreadable = listing.unreadable.first?.reason else {
            Issue.record("expected an unreadable entry, got \(listing.unreadable)")
            return
        }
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
