import Foundation
import TradeCVs

// MARK: - The bundled trade forms

/// The trade CVs that ship with the app, read from the resource folder `Forms` (one folder per market named as the
/// market, one `<trade>.json` per trade in it), with no network. The reading is off the main actor (R19). A market with
/// no folder has no trades. A form that cannot be read is a typed error that names its file, and the other trades still
/// list.
public struct BundledTradeForms: Sendable {
    /// The folder of the forms.
    public let root: URL

    /// The forms of the app's own bundle.
    public init() {
        // The fallback is the path the folder would have: when the resource is missing, nothing is there, and the listing
        // reports it as `no such folder` (and the checks over the forms fail on it) instead of the lookup trapping.
        root = Bundle.module.url(forResource: "Forms", withExtension: nil) ?? Bundle.module.bundleURL.appendingPathComponent("Forms")
    }

    /// The forms of a folder laid out the same way: the tests' fixtures.
    public init(root: URL) {
        self.root = root
    }

    /// The trades of a market, by id, and the forms of it that could not be read.
    @concurrent
    public func trades(in market: Market) async -> TradeList {
        let listing = rawForms(in: market)
        var trades: [BundledTrade] = []
        var unreadable = listing.unreadable
        for raw in listing.forms {
            do throws(BundledFormError) {
                let form = try raw.decoded()
                trades.append(BundledTrade(id: raw.trade, market: market, names: form.names))
            } catch {
                unreadable.append(error)
            }
        }
        return TradeList(trades: trades, unreadable: unreadable.sorted { $0.file < $1.file })
    }

    /// The form of one trade of a market.
    @concurrent
    public func form(of trade: String, in market: Market) async throws(BundledFormError) -> TradeCV {
        try rawForm(of: trade, in: market).decoded()
    }

    /// The form of one trade of a market, with the SHA-256 of its file: the name of the form that a line the coach
    /// proposes keeps (ADR 0046).
    @concurrent
    public func hashedForm(of trade: String, in market: Market) async throws(BundledFormError) -> HashedForm {
        let raw = try rawForm(of: trade, in: market)
        return HashedForm(form: try raw.decoded(), sha256: SHA256.hex(raw.data))
    }

    private func rawForm(of trade: String, in market: Market) throws(BundledFormError) -> RawForm {
        let file = RawForm.name(market: market, trade: trade)
        guard Self.isFileName(trade) else { throw BundledFormError(file: file, reason: .missing) }
        let url = root.appendingPathComponent(file)
        guard FileManager.default.fileExists(atPath: url.path) else { throw BundledFormError(file: file, reason: .missing) }
        return RawForm(market: market, trade: trade, data: try Self.read(url, named: file))
    }

    /// The files of every market's forms as they are, with the ones that could not be read: what the checks over the
    /// bundled forms (the approved list, the catalog's texts) read.
    @concurrent
    public func rawForms() async -> RawFormListing {
        var forms: [RawForm] = []
        var unreadable: [BundledFormError] = []
        for market in Market.allCases {
            let listing = rawForms(in: market)
            forms += listing.forms
            // A folder of forms that is not there is the same fault for every market: said once.
            unreadable += listing.unreadable.filter { !unreadable.contains($0) }
        }
        for entry in strayEntriesOfRoot() where !unreadable.contains(entry) { unreadable.append(entry) }
        return RawFormListing(forms: forms, unreadable: unreadable)
    }

    // MARK: Reading

    /// The only files of the root that are not a market's folder.
    private static let allowedInRoot: Set<String> = ["README.md", "approved.json"]

    /// Files a Mac's Finder writes in any folder it shows: never a form, so neither listed nor reported, or a development
    /// build on a Mac would fail after a look at the folder. Exactly this name: any other file is still reported.
    private static let finderFiles: Set<String> = [".DS_Store"]

    /// What is in the root and is neither a market's folder, by its exact name, nor one of the two allowed files: a
    /// folder such as `it-it` would never be listed, approved or checked, so it is reported.
    private func strayEntriesOfRoot() -> [BundledFormError] {
        // A root that is not there is reported once by the listing of each market.
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isFolder), isFolder.boolValue else { return [] }
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        } catch {
            return [BundledFormError(file: root.lastPathComponent, reason: .unreadable(String(describing: error)))]
        }
        let markets = Set(Market.allCases.map(\.rawValue))
        return names.filter { !markets.contains($0) && !Self.allowedInRoot.contains($0) && !Self.finderFiles.contains($0) }.sorted().map {
            BundledFormError(file: $0, reason: .unreadable("not a market folder (nor README.md or approved.json)"))
        }
    }

    private func rawForms(in market: Market) -> RawFormListing {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isFolder), isFolder.boolValue else {
            return RawFormListing(forms: [], unreadable: [BundledFormError(file: root.lastPathComponent, reason: .unreadable("no such folder"))])
        }
        let folder = root.appendingPathComponent(market.rawValue)
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else {
            return RawFormListing(forms: [], unreadable: [])
        }
        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
        } catch {
            return RawFormListing(forms: [], unreadable: [BundledFormError(file: market.rawValue, reason: .unreadable(String(describing: error)))])
        }
        var forms: [RawForm] = []
        var unreadable: [BundledFormError] = []
        for url in urls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where !Self.finderFiles.contains(url.lastPathComponent) {
            let trade = url.deletingPathExtension().lastPathComponent
            let name = RawForm.name(market: market, trade: trade)
            // Whatever is not a lowercase `.json` file is reported, never skipped: it ships in the bundle.
            guard url.pathExtension == "json", !trade.isEmpty else {
                unreadable.append(BundledFormError(
                    file: market.rawValue + "/" + url.lastPathComponent, reason: .unreadable("not a form: the name does not end in .json")))
                continue
            }
            do {
                // A folder or a link that is named like a form is not one.
                guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                    unreadable.append(BundledFormError(file: name, reason: .unreadable("not a form: not a regular file")))
                    continue
                }
                forms.append(RawForm(market: market, trade: trade, data: try Self.read(url, named: name)))
            } catch let error as BundledFormError {
                unreadable.append(error)
            } catch {
                unreadable.append(BundledFormError(file: name, reason: .unreadable(String(describing: error))))
            }
        }
        return RawFormListing(forms: forms, unreadable: unreadable)
    }

    private static func read(_ url: URL, named name: String) throws(BundledFormError) -> Data {
        do {
            return try Data(contentsOf: url)
        } catch {
            throw BundledFormError(file: name, reason: .unreadable(String(describing: error)))
        }
    }

    /// Whether an id is one file name: no separator and no `..`, so that it never leaves its market's folder.
    private static func isFileName(_ id: String) -> Bool {
        !id.isEmpty && id != "." && id != ".." && !id.contains("/") && !id.contains("\0")
    }
}

// MARK: - What it gives

/// A trade of a market's list: its id, the file's name, and the names and aliases its form carries.
public struct BundledTrade: Sendable, Equatable {
    public let id: String
    public let market: Market
    public let names: TradeNames

    public init(id: String, market: Market, names: TradeNames) {
        self.id = id
        self.market = market
        self.names = names
    }
}

/// The trades of a market, and the forms that could not be read, each named.
public struct TradeList: Sendable, Equatable {
    public let trades: [BundledTrade]
    public let unreadable: [BundledFormError]

    public init(trades: [BundledTrade], unreadable: [BundledFormError]) {
        self.trades = trades
        self.unreadable = unreadable
    }
}

/// A form and the SHA-256 of its file, in 64 lowercase hexadecimal digits.
public struct HashedForm: Sendable, Equatable {
    public let form: TradeCV
    public let sha256: String

    public init(form: TradeCV, sha256: String) {
        self.form = form
        self.sha256 = sha256
    }
}

/// A form's file as it is, with the market and the trade its place gives it.
public struct RawForm: Sendable, Equatable {
    public let market: Market
    /// The file's name without `.json`.
    public let trade: String
    public let data: Data

    public init(market: Market, trade: String, data: Data) {
        self.market = market
        self.trade = trade
        self.data = data
    }

    /// The file's name under the folder of the forms, such as `it-IT/cook.json`.
    public var file: String { Self.name(market: market, trade: trade) }

    static func name(market: Market, trade: String) -> String { market.rawValue + "/" + trade + ".json" }

    /// The form, read strictly, if it is the trade and the market of its place.
    public func decoded() throws(BundledFormError) -> TradeCV {
        let form: TradeCV
        do {
            form = try TradeCV.decoded(from: data)
        } catch {
            throw BundledFormError(file: file, reason: .invalid(error))
        }
        guard form.trade == trade else { throw BundledFormError(file: file, reason: .wrongTrade(found: form.trade)) }
        guard form.market == market else { throw BundledFormError(file: file, reason: .wrongMarket(found: form.market)) }
        return form
    }
}

/// The files of the forms and the ones that could not be read.
public struct RawFormListing: Sendable, Equatable {
    public let forms: [RawForm]
    public let unreadable: [BundledFormError]

    public init(forms: [RawForm], unreadable: [BundledFormError]) {
        self.forms = forms
        self.unreadable = unreadable
    }
}

/// A form that cannot be read, named by its file under the folder of the forms (`it-IT/cook.json`), or the folder itself.
public struct BundledFormError: Error, Sendable, Equatable {
    public enum Reason: Sendable, Equatable {
        /// The market has no such form.
        case missing
        /// The file or the folder cannot be read; the system's reason.
        case unreadable(String)
        /// The file is not a form of this version, as `TradeCV.decoded(from:)` reads it.
        case invalid(FormError)
        /// The form is of another trade than its file's name says.
        case wrongTrade(found: String)
        /// The form is of another market than its folder's.
        case wrongMarket(found: Market)
    }

    public let file: String
    public let reason: Reason

    public init(file: String, reason: Reason) {
        self.file = file
        self.reason = reason
    }
}
