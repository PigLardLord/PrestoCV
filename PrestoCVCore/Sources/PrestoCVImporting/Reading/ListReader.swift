/// Reads the sections that are lists: skills and interests. A group's label is left out as structure; prose, a level
/// in words and a date alone stay visible as text not imported, never turned into a value of their own.
enum ListReader {

    static func readSkills(_ section: Section, into findings: inout Findings) {
        for item in items(of: section, into: &findings) {
            if SkillLevelWords.isLevel(item.text) || item.text.allSatisfy({ Piece.isIcon($0) || $0 == " " }) {
                if !item.text.allSatisfy({ Piece.isIcon($0) || $0 == " " }) { findings.unplace(item, in: section) }
            } else if isOneDateAlone(item) {
                findings.unplace(item, in: section)
            } else if item.words.count <= maxSkillWords {
                findings.cv.skills.append(item.quote())
            } else {
                findings.unplace(item, in: section)
            }
        }
    }

    static func readInterests(_ section: Section, into findings: inout Findings) {
        for item in items(of: section, into: &findings) {
            if item.words.count <= 12 && !isOneDateAlone(item) {
                findings.cv.interests.append(item.quote())
            } else {
                findings.unplace(item, in: section)
            }
        }
    }

    /// An item that is one date and nothing else, a table's year beside its skill or interest ("Project Management |
    /// 2019", a line under it, a cell on its left): no value of the list, and never joined to the value beside it
    /// (#775). An item holding words or numbers besides the date is read as before ("Python 3", "Office 2019").
    private static func isOneDateAlone(_ item: Piece) -> Bool {
        DateReader.isOneDateAlone(item.text)
    }

    /// The items of a list section: its cells split at commas, semicolons and bullets, without a group's label.
    private static func items(of section: Section, into findings: inout Findings) -> [Piece] {
        var items: [Piece] = []
        for block in section.blocks where !findings.consumedBlocks.contains(block.index) {
            if block.kind == .tableHeader {
                findings.leaveOut(block, .markup)
                continue
            }
            var cells = section.cells(of: block, in: findings.document)
            // A row's first cell that labels a group of skills: "Fachlich:", or a short label before a list
            if cells.count >= 2, let first = cells.first,
               first.text.hasSuffix(":") || (first.words.count <= 3 && cells[1].text.contains(",")) {
                findings.leaveOut(first, .categoryLabel)
                cells.removeFirst()
            }
            for cell in cells {
                // A line that is only the label of a group ("Qualities", "Other"): structure, not a skill (#305)
                if cells.count == 1, SkillGroups.isLabel(cell.text) {
                    findings.leaveOut(cell, .categoryLabel)
                    continue
                }
                var content = cell
                if let colon = cell.text.firstIndex(of: ":") {
                    let label = cell.sub(cell.text.startIndex..<colon).trimmed()
                    let rest = cell.sub(cell.text.index(after: colon)..<cell.text.endIndex).trimmed()
                    if !label.isEmpty, label.words.count <= 4, !rest.isEmpty {
                        // A name and its date ("Projektleitung: seit 2019") is no group: the whole cell stays visible
                        if isOneDateAlone(rest) {
                            findings.unplace(cell, in: section)
                            continue
                        }
                        findings.leaveOut(label, .categoryLabel)
                        content = rest
                    }
                }
                items += listItems(of: content, languages: section.languages)
            }
        }
        return items
    }

    /// The items of one cell. Prose is one item, whatever commas it has. In a list of commas, a last item that
    /// starts with a lowercase joining word of the heading's languages loses it ("A, B, and C"); every other item is
    /// kept as written, so an "e commerce" under an English heading stays a name.
    private static func listItems(of content: Piece, languages: Set<CVLanguage>) -> [Piece] {
        let commas = content.text.filter { $0 == "," }.count
        if content.words.count > 12 && !content.text.contains(";") && commas < 3 { return [content] }
        let parts = content.split(by: separators)
        guard parts.count >= 3, !hasOtherSeparator(content) else {
            return isSentence(content, parts: parts) ? [content] : parts
        }
        let items = Array(parts.dropLast()) + [withoutJoiningWord(parts[parts.count - 1], languages: languages)]
        return isSentence(content, parts: items) ? [content] : items
    }

    /// A sentence ends with a full stop (not the dots of a list cut short), is longer than any skill and has an item of
    /// three words or more that starts with a subject ("I led teams"): cut at its commas it would give wrong values.
    /// Length alone proves nothing, and a preposition inside a phrase ("gestione dei progetti") is a noun phrase, so a
    /// list of those stays a list. A capitalised word after "I" is a name in a list of three items or more, and in a
    /// list of skill-sized items when "I" and that word make a known name ("I Ching practice, tea ceremony."; #540).
    private static func isSentence(_ content: Piece, parts: [Piece]) -> Bool {
        guard content.text.hasSuffix("."), !content.text.hasSuffix(".."), content.words.count > maxSkillWords else {
            return false
        }
        let isAListOfSkills = parts.allSatisfy { $0.words.count <= maxSkillWords }
        return parts.contains { part in
            guard part.words.count >= 3 else { return false }
            let isAName = parts.count >= 3 || (isAListOfSkills && EntryVocabulary.opensWithANameWrittenWithI(part.text))
            return EntryVocabulary.startsWithSubject(part.text, capitalisedNextIsAName: isAName)
        }
    }

    private static func hasOtherSeparator(_ content: Piece) -> Bool {
        separators.dropFirst(2).contains { content.text.contains($0) }
    }

    private static func withoutJoiningWord(_ item: Piece, languages: Set<CVLanguage>) -> Piece {
        guard let space = item.text.firstIndex(of: " "),
              languages.contains(where: { joiningWords[$0] == String(item.text[..<space]) }) else { return item }
        let rest = item.sub(item.text.index(after: space)..<item.text.endIndex).trimmed()
        return rest.text.isEmpty || isElectronicTerm(prefix: item.text[..<space], rest: rest.text) ? item : rest
    }

    /// The joining word "e" (Italian, Portuguese) followed by a word that names an electronic service
    /// ("e commerce", "e learning", "e mail") is the prefix of a term written with a space, not a joining word.
    /// Any other joining word ("y business" under a Spanish heading) is still a joiner.
    private static func isElectronicTerm(prefix: Substring, rest: String) -> Bool {
        guard prefix == "e" else { return false }
        // Only the letters count: the closing mark of the last item ("e commerce.") is not part of the word.
        let word = rest.split(separator: " ").first.map { $0.lowercased() } ?? ""
        return electronicWords.contains(String(word.prefix { $0.isLetter }))
    }

    private static let electronicWords: Set<String> = [
        "commerce", "learning", "mail", "business", "government", "health", "banking", "procurement",
        "invoicing", "payment", "payments", "signature", "trading", "shopping", "billing", "marketplace",
        "book", "books", "sports", "voting", "democracy", "participation", "tendering",
    ]

    private static let separators = [", ", ",", "; ", ";", " • ", "•", " · ", "·", " | ", "|", " / ", "\t"]
    /// The word that joins the last item of a list, by language: a one-letter one is also the first word of a name in
    /// another language ("e commerce"), so it counts only under a heading of its own language.
    private static let joiningWords: [CVLanguage: String] = [
        .en: "and", .de: "und", .it: "e", .pt: "e", .es: "y", .fr: "et",
    ]
    private static let maxSkillWords = 6
}

/// The words of a skill's level, which the import never turns into stars.
enum SkillLevelWords {
    static func isLevel(_ text: String) -> Bool {
        words.contains(SectionVocabulary.key(text))
    }

    /// The words, in the form `SectionVocabulary.key` gives.
    static var keys: [String] { Array(words) }

    private static let words: Set<String> = Set([
        "beginner", "basic", "elementary", "intermediate", "advanced", "expert", "proficient", "good", "very good", "excellent",
        "base", "di base", "elementare", "intermedio", "buono", "ottimo", "avanzato", "esperto", "eccellente", "discreto",
        "grundkenntnisse", "gut", "sehr gut", "fortgeschritten", "experte", "expertin", "vertieft", "fundiert",
        "básico", "intermedio", "avanzado", "experto", "bueno", "muy bueno", "alto", "medio", "bajo",
        "débutant", "intermédiaire", "avancé", "expert", "bon", "très bon", "notions", "courant",
        "básico", "intermédio", "intermediário", "avançado", "especialista", "bom", "muito bom",
    ].map(SectionVocabulary.key))
}
