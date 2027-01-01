/// Reads the entries of rows that name their values, "Employer: …" or a table's named columns, as the Europass and the
/// formato europeo have them (ADR 0027). Each value goes to the part its label names. An entry has one value for each
/// of its parts: any other value of a row is kept as a detail, and a second place or period stays visible as text not
/// imported.
struct LabelledRows {
    typealias Line = EntryReader.Line

    let section: Section
    let kind: EntryReader.Kind

    /// The label of a line and its value: the label in the first cell, or before a colon.
    static func label(of cells: [Piece]) -> (EntryVocabulary.EntryLabel, [Piece])? {
        guard let first = cells.first else { return nil }
        if let label = EntryVocabulary.entryLabel(first.text) {
            return (label, Array(cells.dropFirst()))
        }
        guard cells.count == 1, let colon = first.text.firstIndex(of: ":") else { return nil }
        let name = first.sub(first.text.startIndex..<colon).trimmed()
        guard name.words.count <= 9, let label = EntryVocabulary.entryLabel(name.text) else { return nil }
        let value = first.sub(first.text.index(after: colon)..<first.text.endIndex).trimmed()
        return (label, value.isEmpty ? [] : [value])
    }

    /// Adds the entries of the lines to the CV.
    func read(_ lines: [Line], into findings: inout Findings) {
        // Nothing in the rows leaves text out: what a row's period leaves over is asked of the text left out before it
        let leftOut = SpanIndex(findings.leftOut.compactMap(\.span))
        for entry in entries(of: lines) {
            let parts = parts(of: entry, leftOut: leftOut, into: &findings)
            append(parts, check: entry.check, to: &findings)
        }
    }

    // MARK: Where an entry begins

    /// The rows of one entry.
    private struct Entry {
        var rows: [(label: EntryVocabulary.EntryLabel?, values: [Piece])] = []
        /// A row is a line that may be a heading the vocabulary does not know (#454).
        var isDoubtful = false
        var isToCheck = false

        var check: CheckReason? {
            isDoubtful ? .headingUnsure : (isToCheck ? .roleOrEmployerByOrder : nil)
        }

        func has(_ label: EntryVocabulary.EntryLabel) -> Bool {
            rows.contains { $0.label == label }
        }
    }

    private func entries(of lines: [Line]) -> [Entry] {
        var entries: [Entry] = []
        var current = Entry()
        // A label alone on its line names the values of the next one
        var pending: (label: EntryVocabulary.EntryLabel, isDoubtful: Bool)?
        for line in lines {
            let isDoubtful = section.doubtfulHeadings.contains(line.block.index)
            if let label = line.label, line.labelValue.isEmpty {
                pending = (label, isDoubtful)
                continue
            }
            let label = line.label ?? pending?.label
            if opensEntry(line, label: label, after: current), !current.rows.isEmpty {
                entries.append(current)
                current = Entry()
            }
            current.rows.append((label, line.label == nil ? line.cells : line.labelValue))
            current.isDoubtful = current.isDoubtful || isDoubtful || pending?.isDoubtful == true
            current.isToCheck = current.isToCheck || line.isToCheck
            pending = nil
        }
        return current.rows.isEmpty ? entries : entries + [current]
    }

    /// A table says which cell opens an entry; elsewhere a period does, or a second employer or school.
    private func opensEntry(_ line: Line, label: EntryVocabulary.EntryLabel?, after current: Entry) -> Bool {
        if let opensRow = line.opensRow { return opensRow }
        switch label {
        case .period?: return true
        case .employer?: return current.has(.employer)
        case .school?: return current.has(.school)
        default: return false
        }
    }

    // MARK: The parts of an entry

    private struct Parts {
        var period: Sourced<ImportedPeriod>?
        /// The role or the degree.
        var primary: Piece?
        /// The employer or the school.
        var secondary: Piece?
        var location: Sourced<String>?
        var details: [Sourced<String>] = []
    }

    private func parts(of entry: Entry, leftOut: SpanIndex<Int>, into findings: inout Findings) -> Parts {
        var parts = Parts()
        for (label, values) in entry.rows {
            switch label {
            case .period:
                readPeriod(values, leftOut: leftOut, into: &parts, findings: &findings)
            case .employer, .school:
                readSecondary(values, into: &parts, findings: &findings)
            case .role, .qualification:
                if parts.primary == nil {
                    parts.primary = values.first
                    parts.details += values.dropFirst().map { $0.quote() }
                } else {
                    parts.details += values.map { $0.quote() }
                }
            case .location:
                if let first = values.first { setLocation(first.quote(), of: &parts, findings: &findings) }
                unplace(values.dropFirst(), into: &findings)
            case .sector, .duties, .subjects, .level, nil:
                parts.details += values.map { $0.quote() }
            }
        }
        return parts
    }

    private func readPeriod(_ values: [Piece], leftOut: SpanIndex<Int>, into parts: inout Parts,
                            findings: inout Findings) {
        // The label names the value a period, so a range after a software name ("Unity 9.10 – 9.12") is read as one, as
        // a free line would be; the row bounds the entry, so no boundary is in doubt, and the name stays visible as
        // text not imported
        guard parts.period == nil, let value = values.first,
              let match = DateReader.periods(in: value.text).first
                ?? DateReader.periods(in: value.text, readsSoftwareRanges: true).first else {
            parts.details += values.map { $0.quote(check: .periodUnreadable) }
            return
        }
        parts.period = match.period.quoted(from: value.sub(match.range))
        unplace(value.removing([match.range]).filter { !leftOut.holds($0.span) }, into: &findings)
        unplace(values.dropFirst(), into: &findings)
    }

    /// The employer or the school, and the place after its first comma.
    private func readSecondary(_ values: [Piece], into parts: inout Parts, findings: inout Findings) {
        guard parts.secondary == nil, let first = values.first else {
            parts.details += values.map { $0.quote() }
            return
        }
        let names = first.split(by: [", "])
        parts.secondary = names.first
        if let second = names.dropFirst().first, let last = names.last {
            setLocation(second.quote(through: last, in: findings.document), of: &parts, findings: &findings)
        }
        unplace(values.dropFirst(), into: &findings)
    }

    private func setLocation(_ value: Sourced<String>, of parts: inout Parts, findings: inout Findings) {
        if parts.location == nil { parts.location = value } else { findings.unplace(value, in: section) }
    }

    private func unplace(_ values: some Sequence<Piece>, into findings: inout Findings) {
        for value in values { findings.unplace(value, in: section) }
    }

    private func append(_ parts: Parts, check: CheckReason?, to findings: inout Findings) {
        let heading = findings.heading(of: section)
        switch kind {
        case .experience:
            findings.cv.experience.append(ImportedExperience(
                role: parts.primary?.quote(), employer: parts.secondary?.quote(), location: parts.location,
                period: parts.period, details: parts.details, check: check, heading: heading
            ))
        case .education:
            findings.cv.education.append(ImportedEducation(
                degree: parts.primary?.quote(), school: parts.secondary?.quote(), location: parts.location,
                period: parts.period, details: parts.details, check: check, heading: heading
            ))
        }
    }
}
