import Foundation
import PhraseBankUpdates
import TradeCVs

// MARK: - A publication to be signed

/// A signing file that passed every check, with what it changes against the last signed set (ADR 0048, section 8,
/// step 3). Only the desk makes one, from the bytes it hashed; it signs one only after checking it again.
public struct Publication: Sendable, Equatable {
    let file: SigningFile

    public let epoch: Int
    public let version: Int
    /// What the owner compares with the pull request's.
    public let fingerprint: BankHash
    /// The commit of the data repository.
    public let source: String
    /// How many files the bank has with it.
    public let fileCount: Int
    /// Nil for the key's first manifest, which is approved as the whole bank.
    public let previousVersion: Int?
    /// The files it lists that were not signed.
    public let listed: [BankEntry]
    /// The signed files that it lists no more.
    public let leftOut: [BankEntry]
    public let changes: [FileChanges]

    init(_ file: SigningFile, after last: SignedSet?, draw: some SampleDraw, cryptography: some BankCryptography) {
        self.file = file
        epoch = file.manifest.epoch
        version = file.manifest.version
        fingerprint = file.message.fingerprint(by: cryptography)
        source = file.manifest.source
        fileCount = file.manifest.files.count
        previousVersion = last?.manifest.version
        let list = BankListChanges(from: last?.manifest.files ?? [], to: file.manifest.files)
        listed = list.listed
        leftOut = list.leftOut
        var files = last?.files ?? [:]
        for content in file.files { files[content.entry.hash] = content.file }
        changes = list.steps.map { step in
            FileChanges(
                step, old: step.old.flatMap { files[$0.hash] }, new: step.new.flatMap { files[$0.hash] }, draw: draw)
        }
    }

    /// The changed lines that hold every word of `words`, in any case and with or without accents.
    public func lines(with words: String) -> [FoundLine] {
        let words = words.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        return changes.flatMap { file in
            file.lines.filter { line in words.allSatisfy(line.holds) }.map {
                FoundLine(market: file.market, part: file.part, revision: file.new?.revision, line: $0)
            }
        }
    }
}

/// A line that a search found, with the file it is in.
public struct FoundLine: Sendable, Equatable {
    public let market: String
    public let part: String
    /// The revision it comes with; nil for a line of a market and part that is left with no file.
    public let revision: Int?
    public let line: ReviewedLine
}

// MARK: - The changes of a file

/// A line with what happens to it.
public enum ReviewedLine: Sendable, Equatable {
    case added(BankLine)
    case changed(old: BankLine, new: BankLine)
    case removed(BankLine)

    fileprivate func holds(_ word: String) -> Bool {
        let lines = switch self {
        case .added(let line), .removed(let line): [line]
        case .changed(let old, let new): [old, new]
        }
        return lines.contains { line in
            ([line.id] + line.texts + line.gendered.flatMap { [$0.masculine, $0.feminine] }).contains {
                $0.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
    }
}

/// What one file changes against the one before it in its market and part. The report of the publication has the same
/// numbers, counted by the same code.
public struct FileChanges: Sendable, Equatable {
    public let market: String
    public let part: String
    public let old: BankEntry?
    public let new: BankEntry?
    /// The lowest build of PrestoCV that may use each file; nil where there is none.
    public let oldBuild: Int?
    public let newBuild: Int?
    /// All the trades and the lines of the new file.
    public let tradeCount: Int
    public let lineCount: Int
    public let changes: PhraseBankChanges
    /// The added trades with all they hold and their place, and the removed ones with all they held.
    public var addedTrades: [PhraseBankChanges.AddedTrade] { changes.addedTrades }
    public var removedTrades: [BankTrade] { changes.removedTrades }
    /// The trades of both files with a field that is another, each with its old and its new content.
    public var changedTrades: [PhraseBankChanges.ChangedTrade] { changes.changedTrades }
    /// The trades of both files in their old and their new order; nil when it is the same.
    public var tradeOrder: PhraseBankChanges.ChangedOrder? { changes.tradeOrder }
    /// Every changed line: the added, the changed, the removed.
    public let lines: [ReviewedLine]
    /// The same lines, each kind in an order drawn at random.
    private let drawn: [[ReviewedLine]]

    init(_ step: BankListChanges.Step, old: PhraseBankFile?, new: PhraseBankFile?, draw: some SampleDraw) {
        market = step.market
        part = step.part
        self.old = step.old
        self.new = step.new
        oldBuild = old?.minimumBuild
        newBuild = new?.minimumBuild
        tradeCount = new?.trades.count ?? 0
        lineCount = new?.lines.count ?? 0
        let changes = PhraseBankChanges(from: old, to: new)
        self.changes = changes
        let kinds: [[ReviewedLine]] = [
            changes.added.map { .added($0) }, changes.changed.map { .changed(old: $0.old, new: $0.new) },
            changes.removed.map { .removed($0) },
        ]
        lines = kinds.flatMap(\.self)
        drawn = kinds.map { lines in draw.order(of: lines.count).map { lines[$0] } }
    }

    /// The first `count` drawn of each kind, so that a file with many removed lines cannot hide the few it adds. A
    /// larger count brings the same lines and more.
    public func sample(_ count: Int) -> [ReviewedLine] { drawn.flatMap { $0.prefix(count) } }
}
