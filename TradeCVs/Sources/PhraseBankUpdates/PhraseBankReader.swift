import Foundation
import TradeCVs

// MARK: - The bytes the device has

/// The files on the device, in the app or downloaded.
struct HeldBankFiles: Sendable {
    let baseline: any BankBaseline
    let store: any BankFileStore
    let cryptography: any BankCryptography

    struct Held {
        let bytes: Data
        let isBundled: Bool
    }

    /// The bytes held for an entry, not checked yet: the bundled file when it is the one the entry names (ADR 0048,
    /// section 4), else the downloaded one. One that cannot be read is one the device lacks. Throws a cancellation
    /// alone.
    func bytes(of entry: BankEntry) async throws -> Held? {
        let bundled = try await unlessItFails { try await baseline.file(entry.hash, limit: entry.bytes) }
        if let bundled, entry.names(bundled, cryptography) { return Held(bytes: bundled, isBundled: true) }
        let downloaded = try await unlessItFails { try await store.file(entry.hash, limit: entry.bytes) }
        return downloaded.map { Held(bytes: $0, isBundled: false) }
    }

    private func unlessItFails(_ read: () async throws -> Data?) async throws -> Data? {
        do {
            return try await read()
        } catch let cancellation as CancellationError {
            throw cancellation
        } catch {
            return nil
        }
    }
}

// MARK: - The lines of a market

/// The files of a market's bank that this version of the app may use now.
public struct MarketBank: Sendable, Equatable {
    /// Whether the device has a list it trusts. Without one no file is there, and which markets have some is not known.
    public let hasList: Bool
    /// One for each part that gives lines, the curated one first.
    public let files: [UsableBankFile]
    /// The files on the device that were refused on the way to them, for the log. The next refresh sets them aside, or
    /// asks for them again.
    public let refused: [RefusedBankFile]
    /// What was wrong with the trust state, for the log.
    public let faults: [BankTrustFault]
}

/// Reads the files of a market from what the device trusts now (ADR 0048, section 4): the first usable one of the
/// current list for each part, bundled or downloaded. It never waits for the site, writes nothing but what the keeper
/// still has to write, and runs off the caller's actor.
public struct PhraseBankReader: Sendable {
    private let keeper: BankTrustKeeper
    private let held: HeldBankFiles
    private let build: Int

    /// `keeper` is the process's one, which the refresh uses too. `build` is the app's own.
    public init(
        keeper: BankTrustKeeper, files: any BankFileStore, baseline: any BankBaseline, build: Int,
        cryptography: any BankCryptography
    ) {
        self.keeper = keeper
        held = HeldBankFiles(baseline: baseline, store: files, cryptography: cryptography)
        self.build = build
    }

    /// The files of a market; none when the device has none that a list it trusts names. Throws `BankTrustError`, which
    /// is no line either, or a cancellation.
    @concurrent
    public func bank(of market: Market) async throws -> MarketBank {
        var report = try await keeper.load()
        var files: [UsableBankFile] = []
        var refused: [RefusedBankFile] = []
        for part in PhraseBankFile.Part.allCases {
            var choice = try await self.choice(of: part, in: market, from: report.trust)
            if let named = choice, named.used == nil {
                // A refresh may have replaced the list and the files between the two readings, so once more.
                report = try await keeper.load()
                choice = try await self.choice(of: part, in: market, from: report.trust)
            }
            if let used = choice?.used { files.append(used) }
            refused += choice?.refused ?? []
        }
        return MarketBank(
            hasList: report.trust.list != nil, files: files, refused: refused, faults: report.faults)
    }

    /// Nil when the current list names no file for the part.
    private func choice(
        of part: PhraseBankFile.Part, in market: Market, from trust: BankTrust
    ) async throws -> BankFileChoice? {
        guard let list = trust.list, !list.entries(of: part, in: market).isEmpty else { return nil }
        return try await list.file(of: part, in: market, build: build, cryptography: held.cryptography) { entry in
            try await held.bytes(of: entry)?.bytes
        }
    }
}
