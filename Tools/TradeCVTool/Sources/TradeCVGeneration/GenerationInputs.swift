import Foundation
import TradeCVs

// MARK: - What a run starts from

/// The inputs of one trade in one market, prepared before the run: the occupations of the open sources, the norms of
/// the market's lists, the vocabulary the CV may use, and the paths of the norm lists the check reads.
public struct GenerationInputs: Sendable, Equatable {
    /// A slug: lowercase letters, digits and dashes. It names the files the run writes.
    public let trade: String
    public let market: Market
    /// Relative to the inputs file. The check reads them; the model never sees them.
    public let normListPaths: [String]
    /// The occupations of the material, which a line's source must name when its origin is a source.
    public let occupations: [Occupation]
    /// The vocabulary of the material, which the CV copies unchanged: its acronyms are the only capitals the check
    /// lets through inside a sentence, so the model may not add one.
    public let vocabulary: Vocabulary
    /// What the model is given: the inputs without the paths, as compact JSON with sorted keys.
    public let material: String

    public init(
        trade: String, market: Market, normListPaths: [String], occupations: [Occupation] = [], vocabulary: Vocabulary,
        material: String
    ) {
        self.trade = trade
        self.market = market
        self.normListPaths = normListPaths
        self.occupations = occupations
        self.vocabulary = vocabulary
        self.material = material
    }

    private static let fields = ["trade", "market", "occupations", "norms", "vocabulary", "normLists"]
    private static let vocabularyFields = ["slots", "flags", "roles", "employerTypes", "acronyms"]
    private static let sources = ["ESCO", "O*NET", "ROME"]

    /// Reads the inputs. A refusal starts with the field it names.
    public static func decoded(from data: Data) throws(GenerationError) -> GenerationInputs {
        guard var object = JSONValue.parsed(data)?.object else {
            throw GenerationError(message: "the inputs are not a JSON object")
        }
        if let unknown = object.keys.sorted().first(where: { !fields.contains($0) }) {
            throw GenerationError(message: "\(FieldName.shown(unknown)): the inputs have no such field")
        }
        let trade = try slug(object["trade"])
        guard let marketName = object["market"]?.string, let market = Market(rawValue: marketName) else {
            let markets = Market.allCases.map(\.rawValue).joined(separator: ", ")
            throw GenerationError(message: "market: give one of \(markets)")
        }
        let occupations = try checkOccupations(object["occupations"])
        try checkNorms(object["norms"])
        let vocabulary = try checkVocabulary(object["vocabulary"])
        let paths = try texts(object["normLists"], field: "normLists")
        object["normLists"] = nil
        return GenerationInputs(
            trade: trade, market: market, normListPaths: paths, occupations: occupations, vocabulary: vocabulary,
            material: String(decoding: JSONValue.object(object).encoded(), as: UTF8.self))
    }

    private static func slug(_ value: JSONValue?) throws(GenerationError) -> String {
        guard let text = value?.string, !text.isEmpty, text.count <= 64, !text.hasPrefix("-"),
              text.unicodeScalars.allSatisfy({ ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }) else {
            throw GenerationError(message: "trade: give a slug of lowercase letters, digits and dashes")
        }
        return text
    }

    /// Each occupation names its source and its URI there; its other fields go to the model as they are.
    private static func checkOccupations(_ value: JSONValue?) throws(GenerationError) -> [Occupation] {
        guard let occupations = value?.array, !occupations.isEmpty else {
            throw GenerationError(message: "occupations: give at least one occupation of the open sources")
        }
        var checked: [Occupation] = []
        for (index, occupation) in occupations.enumerated() {
            let place = "occupations[\(index)]"
            guard let fields = occupation.object else {
                throw GenerationError(message: "\(place): give an object")
            }
            guard let source = fields["source"]?.string, sources.contains(source) else {
                throw GenerationError(message: "\(place).source: give one of \(sources.joined(separator: ", "))")
            }
            guard let uri = fields["uri"]?.string, !uri.isEmpty else {
                throw GenerationError(message: "\(place).uri: give the occupation's URI in its source")
            }
            checked.append(Occupation(source: source, uri: uri))
        }
        return checked
    }

    /// Each norm is a line of one of the market's lists: the list, the id, the title and the short name, as the check
    /// compares them.
    private static func checkNorms(_ value: JSONValue?) throws(GenerationError) {
        guard let norms = value?.array else {
            throw GenerationError(message: "norms: give the norms of the market's lists, or an empty list")
        }
        for (index, norm) in norms.enumerated() {
            let fields = norm.object ?? [:]
            for field in ["list", "id", "title", "name"] {
                guard let text = fields[field]?.string, !text.isEmpty else {
                    throw GenerationError(message: "norms[\(index)].\(field): give the norm's \(field) as text")
                }
            }
        }
    }

    /// The tokens the CV may use, as the form declares them: slots, flags, roles, employer types and acronyms, each
    /// acronym two to six capital letters.
    private static func checkVocabulary(_ value: JSONValue?) throws(GenerationError) -> Vocabulary {
        guard let fields = value?.object else {
            throw GenerationError(message: "vocabulary: give the slots, flags, roles, employer types and acronyms")
        }
        if let unknown = fields.keys.sorted().first(where: { !vocabularyFields.contains($0) }) {
            throw GenerationError(message: "vocabulary.\(FieldName.shown(unknown)): the vocabulary has no such field")
        }
        var lists: [String: [String]] = [:]
        for field in vocabularyFields {
            lists[field] = try texts(fields[field], field: "vocabulary.\(field)")
        }
        let acronyms = lists["acronyms", default: []]
        if let index = acronyms.firstIndex(where: { !Vocabulary.isAcronym($0) }) {
            throw GenerationError(message: "vocabulary.acronyms[\(index)]: give two to six capital letters")
        }
        return Vocabulary(
            slots: lists["slots", default: []], flags: lists["flags", default: []], roles: lists["roles", default: []],
            employerTypes: lists["employerTypes", default: []], acronyms: acronyms)
    }

    private static func texts(_ value: JSONValue?, field: String) throws(GenerationError) -> [String] {
        guard let items = value?.array else {
            throw GenerationError(message: "\(field): give a list of texts")
        }
        var texts: [String] = []
        for item in items {
            guard let text = item.string, !text.isEmpty else {
                throw GenerationError(message: "\(field): give a list of texts")
            }
            texts.append(text)
        }
        return texts
    }
}
