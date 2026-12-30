import Foundation
import PhraseBankUpdates
import TradeCVs

/// What the updates of the phrase bank start from: the signed manifest that ships with the app, `manifest.json`, and
/// the files beside it (ADR 0048, section 4). The files keep their names, a market and a part, and are found here by
/// the hash of their bytes. It checks nothing else: the updates read the manifest strictly, and compare the bytes of a
/// file with its entry at each use. No manifest ships until the project has its keys, and `manifest()` then throws.
public actor BundledBankBaseline: BankBaseline {
    private struct Place {
        let market: Market
        let part: PhraseBankFile.Part
    }

    private let banks: BundledPhraseBanks
    /// Where each file is, by its hash: worked out at the first call, as a bundle never changes under its app.
    private var places: [String: Place]?

    public init(banks: BundledPhraseBanks) {
        self.banks = banks
    }

    public func manifest() async throws -> Data {
        guard let bytes = try banks.bytes(named: "manifest.json", limit: BankLimits.manifest) else {
            throw BundledBankError(file: "manifest.json", reason: .unreadable("no such file"))
        }
        return bytes
    }

    public func file(_ hash: BankHash, limit: Int) async throws -> Data? {
        let places = try places ?? indexed()
        self.places = places
        guard let place = places[hash.hex] else { return nil }
        return try banks.bytes(named: BundledPhraseBanks.name(of: place.part, in: place.market), limit: limit)
    }

    /// A file that cannot be read is one the app does not ship: the updates then take the site's copy.
    private func indexed() throws -> [String: Place] {
        try banks.checkRoot()
        var places: [String: Place] = [:]
        for market in Market.allCases {
            for part in PhraseBankFile.Part.allCases {
                do throws(BundledBankError) {
                    guard let bytes = try banks.bytes(of: part, in: market) else { continue }
                    places[SHA256.hex(bytes)] = Place(market: market, part: part)
                } catch {
                    continue
                }
            }
        }
        return places
    }
}
