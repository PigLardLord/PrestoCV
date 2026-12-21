import Foundation

// MARK: - Reading a form

/// Why a form could not be read: the path of the field, such as `roles[2].forms[0].neutral`, and what is wrong there.
public struct FormError: Error, Sendable, Equatable {
    public let path: String
    public let reason: String

    public init(path: String, reason: String) {
        self.path = path
        self.reason = reason
    }
}

extension TradeCV {
    /// Reads a CV in the form of schema version 2. An unknown key, a missing field or another schema version fails.
    public static func decoded(from json: Data) throws(FormError) -> TradeCV {
        try strictlyDecoded(TradeCV.self, from: json)
    }
}

func strictlyDecoded<Value: Decodable>(_ type: Value.Type, from json: Data) throws(FormError) -> Value {
    do {
        return try JSONDecoder().decode(type, from: json)
    } catch let error as DecodingError {
        throw FormError(error)
    } catch {
        throw FormError(path: "", reason: "\(error)")
    }
}

extension FormError {
    /// The field a decoding error names: the missing key for a missing field, the place of the value otherwise.
    init(_ error: DecodingError) {
        switch error {
        case .keyNotFound(let key, let context):
            self.init(path: Self.path(of: context.codingPath + [key]), reason: "the field is missing")
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            self.init(path: Self.path(of: context.codingPath), reason: context.debugDescription)
        @unknown default:
            self.init(path: "", reason: "\(error)")
        }
    }

    /// The most of a value of the file that a reason or a path repeats: a file may hold a long value, and the error goes to a log.
    static let echoedCharacters = 40

    /// A value of the file, cut to `echoedCharacters` characters and an ellipsis when it is longer.
    static func shortened(_ written: String) -> String {
        written.count > echoedCharacters ? String(written.prefix(echoedCharacters)) + "…" : written
    }

    /// `roles[2].forms[0].neutral`: an index in brackets, a key after a dot, each key cut as a value of the file.
    static func path(of keys: [any CodingKey]) -> String {
        var path = ""
        for key in keys {
            if let index = key.intValue {
                path += "[\(index)]"
            } else {
                path += (path.isEmpty ? "" : ".") + shortened(key.stringValue)
            }
        }
        return path
    }
}

// MARK: - Values with a fixed set of words

/// A value of the form that is one of a few written words, and is refused without echoing a long value of the file.
func decodeChoice<Value: RawRepresentable<String>>(_ type: Value.Type, noun: String, from decoder: any Decoder) throws -> Value {
    let container = try decoder.singleValueContainer()
    let written = try container.decode(String.self)
    guard let value = Value(rawValue: written) else {
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "\(FormError.shortened(written)) is not \(noun)")
    }
    return value
}

extension Market: Decodable {
    public init(from decoder: any Decoder) throws { self = try decodeChoice(Market.self, noun: "a market", from: decoder) }
}

extension Band: Decodable {
    public init(from decoder: any Decoder) throws { self = try decodeChoice(Band.self, noun: "a band", from: decoder) }
}

extension Origin: Decodable {
    public init(from decoder: any Decoder) throws { self = try decodeChoice(Origin.self, noun: "an origin", from: decoder) }
}

extension Gender: Decodable {
    public init(from decoder: any Decoder) throws { self = try decodeChoice(Gender.self, noun: "a gender", from: decoder) }
}

// MARK: - Strict containers

/// Any key of a JSON object, so that the keys a type does not know can be found.
struct AnyKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    init(stringValue: String) {
        self.stringValue = stringValue
        intValue = nil
    }

    init?(intValue: Int) {
        stringValue = String(intValue)
        self.intValue = intValue
    }

    /// The place of an element of an array.
    init(index: Int) {
        stringValue = String(index)
        intValue = index
    }
}

extension Decoder {
    /// The container of an object whose every key the type knows.
    func strictContainer<Key: CodingKey & CaseIterable>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        let known = Set(Key.allCases.map(\.stringValue))
        let keys = try container(keyedBy: AnyKey.self).allKeys.map(\.stringValue).sorted()
        if let unknown = keys.first(where: { !known.contains($0) }) {
            throw DecodingError.dataCorrupted(DecodingError.Context(
                codingPath: codingPath + [AnyKey(stringValue: unknown)], debugDescription: "the form has no key \(FormError.shortened(unknown))"))
        }
        return try container(keyedBy: type)
    }
}

// MARK: - The form's types

extension TradeCV: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case schemaVersion, trade, market, language, names, roleNames, vocabulary, summary, roles, skills, norms
        case provenance
    }

    /// `roleNames` may be left out, for a trade whose job has the trade's name wherever it is done.
    public init(from decoder: any Decoder) throws {
        let versionContainer = try decoder.container(keyedBy: CodingKeys.self)
        let version = try versionContainer.decode(Int.self, forKey: .schemaVersion)
        guard version == Self.schemaVersion else {
            throw DecodingError.dataCorruptedError(
                forKey: .schemaVersion, in: versionContainer, debugDescription: "schema version \(version) is not \(Self.schemaVersion)")
        }
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        let market = try container.decode(Market.self, forKey: .market)
        let language = try container.decode(String.self, forKey: .language)
        guard language == market.languageTag else {
            throw DecodingError.dataCorruptedError(
                forKey: .language, in: container,
                debugDescription: "the language \(FormError.shortened(language)) is not \(market.languageTag), the language of \(market.rawValue)")
        }
        let summary = try container.decode([SummaryBand].self, forKey: .summary)
        let roles = try container.decode([Line].self, forKey: .roles)
        let skills = try container.decode([SkillLine].self, forKey: .skills).map(\.line)
        try Self.requireOneEntryForEachBand(summary, in: container)
        try Self.requireUniqueIds(summary: summary, roles: roles, skills: skills, at: container.codingPath)
        self.init(
            trade: try container.decode(String.self, forKey: .trade),
            market: market, language: language,
            names: try container.decode(TradeNames.self, forKey: .names),
            roleNames: try container.decodeIfPresent([String: RoleName].self, forKey: .roleNames) ?? [:],
            vocabulary: try container.decode(Vocabulary.self, forKey: .vocabulary),
            summary: summary, roles: roles, skills: skills,
            norms: try container.decode([NormRef].self, forKey: .norms),
            provenance: try container.decode(Provenance.self, forKey: .provenance)
        )
    }

    /// One entry for each band: a band given twice is refused at the second entry, a band left out at the summary.
    private static func requireOneEntryForEachBand(
        _ summary: [SummaryBand], in container: KeyedDecodingContainer<CodingKeys>
    ) throws {
        var seen: Set<Band> = []
        for (index, entry) in summary.enumerated() where !seen.insert(entry.band).inserted {
            throw DecodingError.dataCorrupted(DecodingError.Context(
                codingPath: container.codingPath + [CodingKeys.summary, AnyKey(index: index), AnyKey(stringValue: "band")],
                debugDescription: "the band \(entry.band.rawValue) is given twice"))
        }
        let missing = Band.allCases.filter { !seen.contains($0) }
        guard missing.isEmpty else {
            throw DecodingError.dataCorruptedError(
                forKey: .summary, in: container,
                debugDescription: "the summary has no entry for \(missing.map(\.rawValue).joined(separator: ", "))")
        }
    }

    /// A line id is the id of one line of the CV: the second line with an id is refused, at its `id`.
    private static func requireUniqueIds(summary: [SummaryBand], roles: [Line], skills: [Line], at path: [any CodingKey]) throws {
        var seen: Set<String> = []
        var places: [(path: [AnyKey], id: String)] = []
        for (bandIndex, band) in summary.enumerated() {
            for (index, line) in band.sentences.enumerated() {
                places.append(([AnyKey(stringValue: "summary"), AnyKey(index: bandIndex), AnyKey(stringValue: "sentences"), AnyKey(index: index)], line.id))
            }
        }
        for (index, line) in roles.enumerated() { places.append(([AnyKey(stringValue: "roles"), AnyKey(index: index)], line.id)) }
        for (index, line) in skills.enumerated() { places.append(([AnyKey(stringValue: "skills"), AnyKey(index: index)], line.id)) }
        for place in places where !seen.insert(place.id).inserted {
            throw DecodingError.dataCorrupted(DecodingError.Context(
                codingPath: path + place.path + [AnyKey(stringValue: "id")], debugDescription: "the id \(FormError.shortened(place.id)) is already the id of another line"))
        }
    }
}

extension TradeNames: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case shown, masculine, feminine, aliases
    }

    /// A blank name, and an alias that repeats the shown name or another alias (whatever the case), are refused. The
    /// name for a man and the name for a woman are given both, or both left out.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        let shown = try container.decode(String.self, forKey: .shown)
        let aliases = try container.decode([String].self, forKey: .aliases)
        guard !shown.allSatisfy(\.isWhitespace) else {
            throw DecodingError.dataCorruptedError(forKey: .shown, in: container, debugDescription: "the shown name is blank")
        }
        let gendered = try decodeGendered(in: container, masculine: .masculine, feminine: .feminine)
        var seen: Set<String> = [shown.lowercased()]
        for (index, alias) in aliases.enumerated() {
            let path = container.codingPath + [CodingKeys.aliases, AnyKey(index: index)]
            guard !alias.allSatisfy(\.isWhitespace) else {
                throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: path, debugDescription: "the alias is blank"))
            }
            guard seen.insert(alias.lowercased()).inserted else {
                throw DecodingError.dataCorrupted(DecodingError.Context(
                    codingPath: path, debugDescription: "\(FormError.shortened(alias)) is already a name of the trade"))
            }
        }
        self.init(shown: shown, gendered: gendered, aliases: aliases)
    }
}

extension RoleName: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case shown, masculine, feminine
    }

    /// Read as the trade's names, without aliases: a blank name is refused, and the name for a man and the name for a
    /// woman are given both, or both left out.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        let shown = try container.decode(String.self, forKey: .shown)
        guard !shown.allSatisfy(\.isWhitespace) else {
            throw DecodingError.dataCorruptedError(
                forKey: .shown, in: container, debugDescription: "the shown name is blank")
        }
        self.init(shown: shown, gendered: try decodeGendered(in: container, masculine: .masculine, feminine: .feminine))
    }
}

/// The name for a man and the name for a woman, at the keys `masculine` and `feminine`, or nil when both are left out:
/// one without the other is refused at the one left out, and a blank one where it is.
private func decodeGendered<Key: CodingKey>(
    in container: KeyedDecodingContainer<Key>, masculine masculineKey: Key, feminine feminineKey: Key
) throws -> GenderedName? {
    let masculine = try container.decodeIfPresent(String.self, forKey: masculineKey)
    let feminine = try container.decodeIfPresent(String.self, forKey: feminineKey)
    for (key, name) in [(masculineKey, masculine), (feminineKey, feminine)]
    where name?.allSatisfy(\.isWhitespace) == true {
        throw DecodingError.dataCorruptedError(
            forKey: key, in: container, debugDescription: "the \(key.stringValue) name is blank")
    }
    switch (masculine, feminine) {
    case (let masculine?, let feminine?):
        return GenderedName(masculine: masculine, feminine: feminine)
    case (nil, nil):
        return nil
    case (.some, nil), (nil, .some):
        let missing = masculine == nil ? masculineKey : feminineKey
        let given = masculine == nil ? feminineKey : masculineKey
        throw DecodingError.dataCorrupted(DecodingError.Context(
            codingPath: container.codingPath + [missing],
            debugDescription: "a \(given.stringValue) name needs its \(missing.stringValue) one beside it"))
    }
}

extension Vocabulary: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case slots, flags, roles, employerTypes, acronyms
    }

    /// The fewest and the most letters of an acronym.
    static let acronymLetters = 2...6

    /// An acronym is two to six capital letters and nothing else: no digit, no lowercase letter, no space.
    public static func isAcronym(_ word: String) -> Bool {
        acronymLetters.contains(word.count) && word.allSatisfy { $0.isLetter && $0.isUppercase }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        let acronyms = try container.decode([String].self, forKey: .acronyms)
        if let index = acronyms.firstIndex(where: { !Self.isAcronym($0) }) {
            throw DecodingError.dataCorrupted(DecodingError.Context(
                codingPath: container.codingPath + [CodingKeys.acronyms, AnyKey(index: index)],
                debugDescription: "\(FormError.shortened(acronyms[index])) is not two to six capital letters"))
        }
        self.init(
            slots: try container.decode([String].self, forKey: .slots),
            flags: try container.decode([String].self, forKey: .flags),
            roles: try container.decode([String].self, forKey: .roles),
            employerTypes: try container.decode([String].self, forKey: .employerTypes),
            acronyms: acronyms
        )
    }
}

extension SummaryBand: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case band, sentences
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        self.init(band: try container.decode(Band.self, forKey: .band), sentences: try container.decode([Line].self, forKey: .sentences))
    }
}

extension Line: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, forms, requires, core, origin, source
    }

    /// `core` may be left out, for a line that is not the core of the trade.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        let forms = try container.decode([Forms].self, forKey: .forms)
        guard !forms.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .forms, in: container, debugDescription: "a line needs at least one wording")
        }
        self.init(
            id: try container.decode(String.self, forKey: .id),
            forms: forms,
            requires: try container.decode([Requirement].self, forKey: .requires),
            core: try container.decodeIfPresent(Bool.self, forKey: .core) ?? false,
            origin: try container.decode(Origin.self, forKey: .origin),
            source: try container.decode(String.self, forKey: .source)
        )
    }
}

/// A skill as the form writes it: a short `name` where a line has its `forms`, read as a line with that one neutral
/// wording.
struct SkillLine: Decodable {
    let line: Line

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, name, requires, core, origin, source
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        line = Line(
            id: try container.decode(String.self, forKey: .id),
            forms: [.neutral(try container.decode(String.self, forKey: .name))],
            requires: try container.decode([Requirement].self, forKey: .requires),
            core: try container.decodeIfPresent(Bool.self, forKey: .core) ?? false,
            origin: try container.decode(Origin.self, forKey: .origin),
            source: try container.decode(String.self, forKey: .source))
    }
}

extension Forms: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case neutral, masculine, feminine
    }

    /// `{"neutral": …}`, or `{"masculine": …, "feminine": …}`: never a neutral wording beside gendered ones. A key that is
    /// present counts, whatever its value: `"neutral": null` beside gendered wordings is a mix, not a missing key.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        if container.contains(.neutral) {
            guard !container.contains(.masculine), !container.contains(.feminine) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .neutral, in: container, debugDescription: "a wording is neutral or gendered, not both")
            }
            self = .neutral(try container.decode(String.self, forKey: .neutral))
        } else {
            self = .gendered(
                masculine: try container.decode(String.self, forKey: .masculine),
                feminine: try container.decode(String.self, forKey: .feminine))
        }
    }
}

extension Requirement: Decodable {
    /// `flag:x`, `role:x`, `had:type`, `only:type` or `band:b`, with a leading `!` when negated.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let written = try container.decode(String.self)
        let negated = written.first == "!"
        let body = negated ? written.dropFirst() : Substring(written)
        guard let colon = body.firstIndex(of: ":"), let kind = Kind(rawValue: String(body[..<colon])),
              body.index(after: colon) < body.endIndex
        else {
            let kinds = "flag:x, role:x, had:type, only:type or band:b"
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "\(FormError.shortened(written)) is not \(kinds)")
        }
        self.init(kind, String(body[body.index(after: colon)...]), negated: negated)
    }
}

extension NormRef: Decodable {
    enum Keys: String, CodingKey, CaseIterable {
        case list, id, title, name, requires
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: Keys.self)
        self.init(
            list: try container.decode(String.self, forKey: .list),
            id: try container.decode(String.self, forKey: .id),
            title: try container.decode(String.self, forKey: .title),
            name: try container.decode(String.self, forKey: .name),
            requires: try container.decode([Requirement].self, forKey: .requires)
        )
    }
}

extension Provenance: Decodable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case promptVersion, date, inputsHash
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.strictContainer(keyedBy: CodingKeys.self)
        self.init(
            promptVersion: try container.decode(String.self, forKey: .promptVersion),
            date: try container.decode(String.self, forKey: .date),
            inputsHash: try container.decode(String.self, forKey: .inputsHash)
        )
    }
}
