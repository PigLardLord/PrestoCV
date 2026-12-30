import Foundation
import PhraseBankUpdates
import TradeCVs

// MARK: - The report of a publication

/// What the owner approves a publication on (ADR 0048, section 8, step 1): what changed against the last signed
/// manifest of the key in use. The signing app compares with the same, so the numbers of the two are the same.
struct PublicationReport {
    /// A panel's result, as whoever ran it wrote it; nil when none was given.
    let panels: String?
    /// The most lines of a sample, for each market and part.
    let sample: Int
    let last: BankManifest?
    let sections: [Section]
    private let list: BankListChanges

    /// A listed file that the last signed manifest has not, against the one before it in its market and part; or a
    /// market and part whose newest file was left out, with no new one.
    struct Section {
        let place: String
        let old: BankEntry?
        let new: BankEntry?
        let file: PhraseBankFile?
        /// The lowest app build that could use the old file.
        let oldBuild: Int?
        let changes: PhraseBankChanges
        let sample: [Sampled]
    }

    enum Sampled: Equatable {
        case added(BankLine)
        case changed(PhraseBankChanges.ChangedLine)
    }

    init(of repository: DataRepository, after merged: MergedBranch, panels: String?, sample: Int) throws {
        self.panels = panels
        self.sample = sample
        let history = try repository.history(), last = history.last, files = try repository.approvedFiles()
        try repository.check(try repository.approved(), after: history, merged)
        self.last = last
        list = BankListChanges(from: last?.files ?? [], to: files.map(\.entry))
        func file(_ entry: BankEntry?) throws -> PhraseBankFile? {
            try entry.map { entry in try files.first { $0.entry == entry }?.file ?? repository.built(entry).file }
        }
        sections = try list.steps.map { step in
            let old = try file(step.old), new = try file(step.new), changes = PhraseBankChanges(from: old, to: new)
            return Section(
                place: "\(step.market) \(step.part)", old: step.old, new: step.new, file: new,
                oldBuild: old?.minimumBuild, changes: changes,
                sample: Self.sample(sample, of: changes, seed: step.new?.hash.hex ?? "", repository.cryptography))
        }
    }

    /// The lines whose hash with the file's is lowest: the same at every run, and nobody chooses them without changing
    /// the file. The app that signs draws its own.
    private static func sample(
        _ count: Int, of changes: PhraseBankChanges, seed: String, _ cryptography: any BankCryptography
    ) -> [Sampled] {
        let lines = changes.added.map { ($0.id, Sampled.added($0)) }
            + changes.changed.map { ($0.new.id, Sampled.changed($0)) }
        let ranked = lines.map { (BankHash(of: Data("\(seed) \($0.0)".utf8), by: cryptography).hex, $0.1) }
        return ranked.sorted { $0.0 < $1.0 }.prefix(count).map(\.1)
    }

    // MARK: The text

    /// The report in Markdown. A text of the bank stands in a code span and the panels' in a fence, since the text rule
    /// lets through signs that Markdown reads, such as `&lt;`.
    var text: String {
        var lines = ["# Publication of the phrase bank", ""]
        if let last {
            lines.append("Against the last signed manifest, epoch \(last.epoch) version \(last.version):")
            lines.append("`\(last.fingerprint.grouped)`")
        } else {
            lines.append("The key in use has signed no manifest, so this is the whole bank.")
        }
        lines += ["", "## Files", ""]
        lines += list.listed.map { "- listed: \(Self.words($0))" }
        lines += list.leftOut.map { "- left out: \(Self.words($0))" }
        if list.listed.isEmpty, list.leftOut.isEmpty { lines.append("The list is the signed one.") }
        for section in sections { lines += [""] + text(of: section) }
        lines += ["", "## Checks", ""] + checks
        lines += ["", "## Panels", ""]
        lines += panels.map { ["As given with --panels, not verified by this tool:", "", PrintedText.block($0)] }
            ?? ["**No panel's result was given for this report.**"]
        lines += ["", "No person who hires has read these lines."]
        return lines.joined(separator: "\n") + "\n"
    }

    private static func words(_ entry: BankEntry) -> String {
        "\(entry.market) \(entry.part) revision \(entry.revision), \(entry.bytes) bytes, `\(entry.hash.hex)`"
    }

    private func text(of section: Section) -> [String] {
        let changes = section.changes
        let before = section.old.map { "revision \($0.revision)" } ?? "nothing"
        let after = section.new.map { "revision \($0.revision)" } ?? "nothing"
        var lines = ["## \(section.place): from \(before) to \(after)", ""]
        if let file = section.file {
            let before = section.oldBuild.flatMap { $0 == file.minimumBuild ? nil : ", before from \($0)" } ?? ""
            lines.append("- \(file.trades.count) trades, \(file.lines.count) lines, for builds from "
                + "\(file.minimumBuild)\(before)")
        }
        lines += [
            "- lines added: \(Self.byOrigin(changes.added))",
            "- lines changed: \(Self.byOrigin(changes.changed.map(\.new)))",
            "- lines removed: \(Self.byOrigin(changes.removed))",
            "- trades added: \(Self.list(changes.addedTrades.map(\.trade.id)))",
        ]
        lines += changes.addedTrades.flatMap { Self.text(of: $0.trade, place: $0.place) }
        lines += [
            "- trades changed (names, occupations, needs, close trade, qualifications, which lines or their order): "
                + Self.list(changes.changedTrades.map(\.id)),
        ]
        lines += changes.changedTrades.flatMap(Self.text(of:))
        lines.append("- trades removed: \(Self.list(changes.removedTrades.map(\.id)))")
        lines += changes.removedTrades.flatMap { Self.text(of: $0, place: nil) }
        if let order = changes.tradeOrder {
            lines += [
                "- order of the trades that stay: \(Self.words(order.new))", "  - before: \(Self.words(order.old))",
            ]
        }
        lines += [
            "- printed names of qualifications added, changed or removed: \(changes.qualificationNames.count)",
        ]
        lines += changes.qualificationNames.map { "  - \(PrintedText.code($0.token)), \(Self.words($0))" }
        guard !section.sample.isEmpty else { return lines }
        let total = changes.added.count + changes.changed.count
        lines += ["", "A sample, \(section.sample.count) of the \(total) lines added or changed:", ""]
        lines += section.sample.flatMap { sampled in
            switch sampled {
            case .added(let line): ["- \(PrintedText.code(line.id)), added: \(Self.wordings(line))"]
            case .changed(let line):
                [
                    "- \(PrintedText.code(line.new.id)), changed: \(Self.wordings(line.new))",
                    "  - before: \(Self.wordings(line.old))",
                ]
            }
        }
        return lines
    }

    /// An added or a removed trade with every field, an empty one too: a trade that takes another id is one of each,
    /// and a need it loses with that shows only there.
    private static func text(of trade: BankTrade, place: Int?) -> [String] {
        ["  - \(PrintedText.code(trade.id)), names: \(words(trade.names))"]
            + (place.map { ["    - place among the trades: \($0)"] } ?? [])
            + [
                "    - needs: \(words(trade.needs))", "    - close trade: \(words(trade.closeTrade))",
                "    - occupations: \(words(trade.occupations))",
                "    - qualifications: \(words(trade.qualifications))",
                "    - lines offered: \(list(trade.lineIDs))",
            ]
    }

    /// Each field of a trade that is another, new and old.
    private static func text(of trade: PhraseBankChanges.ChangedTrade) -> [String] {
        let old = trade.old, new = trade.new, id = PrintedText.code(trade.id)
        func change(_ name: String, _ new: String, _ old: String) -> [String] {
            ["  - \(id), \(name): \(new)", "    - before: \(old)"]
        }
        return trade.fields.flatMap { field in
            switch field {
            case .names: change("names", words(new.names), words(old.names))
            case .occupations: change("occupations", words(new.occupations), words(old.occupations))
            case .needs: change("needs", words(new.needs), words(old.needs))
            case .closeTrade: change("close trade", words(new.closeTrade), words(old.closeTrade))
            case .qualifications: change("qualifications", words(new.qualifications), words(old.qualifications))
            case .lines: text(ofLinesOf: trade, id)
            }
        }
    }

    /// Which lines a trade offers now: with the place of each added one, since the first are shown first.
    private static func text(ofLinesOf trade: PhraseBankChanges.ChangedTrade, _ id: String) -> [String] {
        let added = Set(trade.addedLines), removed = trade.removedLines
        let places = trade.new.lineIDs.enumerated().filter { added.contains($0.element) }.map {
            "\(PrintedText.code($0.element)) at \($0.offset + 1)"
        }
        var lines: [String] = []
        if !places.isEmpty { lines.append("  - \(id), lines offered too: \(places.joined(separator: ", "))") }
        if !removed.isEmpty { lines.append("  - \(id), lines offered no more: \(words(removed))") }
        if let order = trade.lineOrder {
            lines += [
                "  - \(id), order of the lines that stay: \(words(order.new))", "    - before: \(words(order.old))",
            ]
        }
        return lines
    }

    private static func words(_ value: String?) -> String { value.map(PrintedText.code) ?? "nothing" }

    private static func words(_ values: [String]) -> String {
        values.isEmpty ? "nothing" : values.map(PrintedText.code).joined(separator: ", ")
    }

    /// The shown name, those for a man and a woman, and the ones a search finds it by.
    private static func words(_ names: TradeNames) -> String {
        let gendered = names.gendered.map {
            ["m \(PrintedText.code($0.masculine)) / f \(PrintedText.code($0.feminine))"]
        } ?? []
        let aliases = names.aliases.isEmpty
            ? [] : ["also \(names.aliases.map(PrintedText.code).joined(separator: ", "))"]
        return ([PrintedText.code(names.shown)] + gendered + aliases).joined(separator: " · ")
    }

    private static func words(_ name: PhraseBankChanges.ChangedName) -> String {
        switch (name.old.map(PrintedText.code), name.new.map(PrintedText.code)) {
        case (nil, let new?): "added: \(new)"
        case (let old?, let new?): "changed: \(new), before: \(old)"
        case (let old?, nil): "removed: \(old)"
        case (nil, nil): "no name"
        }
    }

    private static func list(_ ids: [String]) -> String {
        ids.isEmpty ? "0" : "\(ids.count) (\(ids.map(PrintedText.code).joined(separator: ", ")))"
    }

    /// Everything a person would read of a line, and what it asks for.
    private static func wordings(_ line: BankLine) -> String {
        let gendered = line.gendered.map {
            "m \(PrintedText.code($0.masculine)) / f \(PrintedText.code($0.feminine))"
        }
        let notes = [line.section.rawValue] + (line.needs.map { ["needs \(PrintedText.code($0))"] } ?? [])
            + (line.machine ? ["machine translation"] : []) + ["source \(PrintedText.code(line.source))"]
        let texts = line.texts.map(PrintedText.code) + gendered
        return texts.joined(separator: " · ") + " [\(notes.joined(separator: ", "))]"
    }

    private static let origins: [(origin: BankOrigin, name: String)] = [
        (.prestoCV, "written for the bank"), (.esco, "ESCO"), (.onet, "O*NET"), (.rome, "ROME"), (.noc, "NOC"),
        (.nationalCareers, "National Careers Service"),
    ]

    private static func byOrigin(_ lines: [BankLine]) -> String {
        let counts = origins.compactMap { origin, name in
            let count = lines.count { $0.origin == origin }
            return count == 0 ? nil : "\(name) \(count)"
        }
        return counts.isEmpty ? "0" : "\(lines.count) (\(counts.joined(separator: ", ")))"
    }

    // MARK: The checks

    /// The checks this tool runs; a file that fails one of the first four stops the report. What it does not check is
    /// said too, so that nobody reads its silence as a pass.
    private var checks: [String] {
        let files = sections.compactMap { section in
            section.new.flatMap { new in section.file.map { ("\(section.place) revision \(new.revision)", $0) } }
        }
        var lines = [
            "- passed: the strict reading of every listed file, by the app's own reader",
            "- passed: the text rule on every line and name (characters, length, no address)",
            "- passed: a source of a known origin on every line, and every id once",
            "- passed: each listed file is the one its text or its entry names, within \(BankLimits.file) bytes",
        ]
        let repeated = files.flatMap { place, file in Self.repeated(in: file).map { "\(place), \($0)" } }
        lines.append(repeated.isEmpty
            ? "- passed: no two lines of a trade with the same wording"
            : "- **to look at:** \(repeated.count) wordings on two lines of a trade")
        lines += repeated.map { "  - \($0)" }
        for (place, file) in files {
            let gaps = file.trades.reduce(into: Set<String>()) { $0.formUnion($1.gaps) }
            let qualifications = Set(file.trades.flatMap(\.qualifications))
            lines.append("- to compare with the app, \(place): gaps \(Self.list(gaps.sorted())); "
                + "qualifications \(Self.list(qualifications.sorted()))")
        }
        lines.append("- **not checked by this tool:** a fact stated in a line, and lines that say nearly the same")
        return lines
    }

    /// The wordings that two lines of one trade share, whatever their case.
    private static func repeated(in file: PhraseBankFile) -> [String] {
        file.trades.flatMap { trade in
            var lines: [String: String] = [:]
            return trade.lines(holding: Set(trade.qualifications), knowing: trade.gaps).flatMap { line in
                line.texts.compactMap { text in
                    lines.updateValue(line.id, forKey: text.lowercased()).map {
                        "\(PrintedText.code(trade.id)): \(PrintedText.code($0)) and \(PrintedText.code(line.id)): "
                            + PrintedText.code(text)
                    }
                }
            }
        }
    }
}
