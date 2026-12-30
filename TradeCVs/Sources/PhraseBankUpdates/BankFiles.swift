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
    /// Whether the bytes are those the entry names, by their length and hash.
    func names(_ bytes: Data, _ cryptography: some BankCryptography) -> Bool {
        bytes.count == self.bytes && BankHash(of: bytes, by: cryptography) == hash
    }

    /// The file of this entry, checked in the order of ADR 0048, section 5: its length and hash before it is read. A
    /// `minimumBuild` above the app's refuses nothing here: the file waits for the version that can use it.
    public func file(from bytes: Data, cryptography: some BankCryptography) throws(BankFileRefusal) -> PhraseBankFile {
        guard names(bytes, cryptography) else { throw .notReceived }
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

/// Bytes that are not the file their entry names, or break its rules.
public struct RefusedBankFile: Sendable, Equatable {
    public let entry: BankEntry
    public let refusal: BankFileRefusal
}

/// The outcome for a market and part.
public struct BankFileChoice: Sendable, Equatable {
    /// Nil when the market and part gives no lines.
    public let used: UsableBankFile?
    /// The newer entries whose bytes were refused, to be set aside or asked for again as `BankFileRefusal` says.
    public let refused: [RefusedBankFile]
}

extension BankList {
    /// The entries of a market and part whose schema this version reads, newest first.
    func entries(of part: PhraseBankFile.Part, in market: Market) -> [BankEntry] {
        entries.filter {
            $0.market == market.rawValue && $0.part == part.rawValue && $0.schema == PhraseBankFile.schema
        }
    }

    /// The first usable file of a market and part (ADR 0048, section 4). `read` gives the bytes the device has for an
    /// entry, or nil when it has none or set them aside; every check of them is here, so no store can skip one. Only
    /// entries of the list are ever asked for, so an earlier download that it does not name cannot come back. It runs
    /// off the caller's actor, since a file may be large.
    @concurrent
    public func file(
        of part: PhraseBankFile.Part, in market: Market, build: Int, cryptography: any BankCryptography,
        read: @Sendable (BankEntry) async throws -> Data?
    ) async rethrows -> BankFileChoice {
        var refused: [RefusedBankFile] = []
        for entry in entries(of: part, in: market) {
            guard let bytes = try await read(entry) else { continue }
            do throws(BankFileRefusal) {
                let file = try entry.file(from: bytes, cryptography: cryptography)
                if file.minimumBuild <= build {
                    return BankFileChoice(used: UsableBankFile(entry: entry, file: file), refused: refused)
                }
            } catch {
                refused.append(RefusedBankFile(entry: entry, refusal: error))
            }
        }
        return BankFileChoice(used: nil, refused: refused)
    }
}
