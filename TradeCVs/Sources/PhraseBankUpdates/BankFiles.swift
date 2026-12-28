import Foundation
import TradeCVs

// MARK: - One file

/// Why the bytes of a file are not used.
public enum BankFileRefusal: Error, Sendable, Equatable {
    /// They are not the bytes the entry names: the file was not received, and is asked for again.
    case notReceived
    /// They are, and the bank's reader refuses them: the same bytes would fail again, so the hash is set aside.
    case unreadable(FormError)
    /// They are, and the file is of another market, part or schema than its entry says. Set aside too.
    case otherEntry
}

extension BankEntry {
    /// The file of this entry, checked in the order of ADR 0048, section 5: its length and hash before it is read. A
    /// `minimumBuild` above the app's refuses nothing here: the file waits for the version that can use it.
    public func file(from bytes: Data, cryptography: some BankCryptography) throws(BankFileRefusal) -> PhraseBankFile {
        guard bytes.count == self.bytes, BankHash(of: bytes, by: cryptography) == hash else { throw .notReceived }
        let file: PhraseBankFile
        do throws(FormError) {
            file = try PhraseBankFile.decoded(from: bytes)
        } catch {
            throw .unreadable(error)
        }
        guard file.market.rawValue == market, file.part.rawValue == part, schema == PhraseBankFile.schema else {
            throw .otherEntry
        }
        return file
    }
}

// MARK: - Which file an app version uses

/// The file a market and part is read from, with the entry that names it.
public struct UsableBankFile: Sendable, Equatable {
    public let entry: BankEntry
    public let file: PhraseBankFile
}

extension BankList {
    /// The entries of a market and part whose schema this version reads, newest first.
    public func entries(of part: PhraseBankFile.Part, in market: Market) -> [BankEntry] {
        entries.filter {
            $0.market == market.rawValue && $0.part == part.rawValue && $0.schema == PhraseBankFile.schema
        }
    }

    /// The first usable file of a market and part (ADR 0048, section 4), or nil when it gives no lines. `read` gives
    /// the checked file of an entry, or nil when the device does not have it or set it aside. Only entries of the list
    /// are ever asked for, so an earlier download that it does not name cannot come back.
    public func file(
        of part: PhraseBankFile.Part, in market: Market, build: Int,
        read: (BankEntry) async throws -> PhraseBankFile?
    ) async rethrows -> UsableBankFile? {
        for entry in entries(of: part, in: market) {
            if let file = try await read(entry), file.minimumBuild <= build {
                return UsableBankFile(entry: entry, file: file)
            }
        }
        return nil
    }
}
