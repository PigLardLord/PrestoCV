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
    private let entries: (added: [BankEntry], left: [BankEntry])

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
        let listed = files.map(\.entry), signed = last?.files ?? []
        entries = (listed.filter { !signed.contains($0) }, signed.filter { !listed.contains($0) })
        let places = Set((listed + signed).map { Place(market: $0.market, part: $0.part) }).sorted()
        sections = try places.flatMap { place in
            func section(from old: Listed?, to new: Listed?) -> Section {
                let changes = PhraseBankChanges(from: old?.file, to: new?.file)
                return Section(
                    place: "\(place.market) \(place.part)", old: old?.entry, new: new?.entry, file: new?.file,
                    oldBuild: old?.file.minimumBuild, changes: changes,
                    sample: Self.sample(sample, of: changes, seed: new?.entry.hash.hex ?? "", repository.cryptography))
            }
            var before: Listed? = try signed.first(where: place.holds).map { ($0, try repository.built($0).file) }
            let here: [Listed] = files.filter { place.holds($0.entry) }.map { ($0.entry, $0.file) }
            // The oldest first: a device may use any of them, so each is told, not the newest alone.
            let new = here.filter { !signed.contains($0.entry) }.reversed()
            if new.isEmpty, before?.entry != here.first?.entry { return [section(from: before, to: here.first)] }
            return new.map { file in
                defer { before = file }
                return section(from: before, to: file)
            }
        }
    }

    private typealias Listed = (entry: BankEntry, file: PhraseBankFile)

    private struct Place: Hashable, Comparable {
        let market: String
        let part: String
        func holds(_ entry: BankEntry) -> Bool { entry.market == market && entry.part == part }
        static func < (one: Place, other: Place) -> Bool { (one.market, one.part) < (other.market, other.part) }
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
        lines += entries.added.map { "- listed: \(Self.words($0))" }
        lines += entries.left.map { "- left out: \(Self.words($0))" }
        if entries.added.isEmpty, entries.left.isEmpty { lines.append("The list is the signed one.") }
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
            "- trades added: \(Self.list(changes.addedTrades))",
        ]
        let added = Set(changes.addedTrades)
        lines += (section.file?.trades ?? []).filter { added.contains($0.id) }.map {
            "  - \(PrintedText.code($0.id)), names: \(Self.words($0.names))"
        }
        lines += [
            "- trades changed (names, occupations, qualifications or which lines): \(Self.list(changes.changedTrades))",
        ]
        lines += changes.tradeNames.flatMap {
            ["  - \(PrintedText.code($0.id)), names: \(Self.words($0.new))", "    - before: \(Self.words($0.old))"]
        }
        lines += [
            "- trades removed: \(Self.list(changes.removedTrades))",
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
