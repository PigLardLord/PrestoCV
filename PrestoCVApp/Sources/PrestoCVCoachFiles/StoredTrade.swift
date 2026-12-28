import TradeCVs
import TradeCoach

extension CoachSessionFileV1 {
    /// A trade of the phrase bank as the session's file keeps it: what its questions read, and no more. Its aliases
    /// are for the search, which is over.
    struct StoredTrade: Codable, Equatable {
        /// The most qualifications of a trade.
        static let maxQualifications = 100

        let id: String
        let names: StoredNames
        let needs: [String]
        let qualifications: [String]
        let close: StoredClose?
        let qualificationNames: [String: String]

        private enum CodingKeys: String, CodingKey, CaseIterable {
            case id, names, needs, qualifications, close, qualificationNames
        }

        init(_ entry: TradeEntry) {
            id = entry.trade
            names = StoredNames(entry.names)
            needs = entry.needs
            qualifications = entry.qualifications
            close = entry.close.map {
                StoredClose(names: StoredNames($0.names), qualifications: $0.qualifications)
            }
            qualificationNames = entry.qualificationNames
        }

        init(from decoder: any Decoder) throws {
            try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            names = try container.decode(StoredNames.self, forKey: .names)
            needs = try container.decode([String].self, forKey: .needs)
            qualifications = try container.decode([String].self, forKey: .qualifications)
            close = try container.decodeIfPresent(StoredClose.self, forKey: .close)
            qualificationNames = try container.decode([String: String].self, forKey: .qualificationNames)
        }

        var entry: TradeEntry {
            TradeEntry(
                trade: id, names: names.names, needs: needs, qualifications: qualifications,
                close: close.map { CloseTrade(names: $0.names.names, qualifications: $0.qualifications) },
                qualificationNames: qualificationNames)
        }

        var isValid: Bool {
            CoachSessionFileV1.isID(id) && names.isValid && Self.areTokens(needs) && Self.areTokens(qualifications)
                && (close.map { $0.names.isValid && Self.areTokens($0.qualifications) } ?? true)
                && Self.areTokens(Array(qualificationNames.keys))
                && qualificationNames.values.allSatisfy(CoachSessionFileV1.isID)
        }

        private static func areTokens(_ tokens: [String]) -> Bool {
            tokens.count <= maxQualifications && tokens.allSatisfy(CoachSessionFileV1.isID)
        }
    }

    /// The close trade of one of the bank, with its names and qualifications.
    struct StoredClose: Codable, Equatable {
        let names: StoredNames
        let qualifications: [String]

        private enum CodingKeys: String, CodingKey, CaseIterable { case names, qualifications }

        init(names: StoredNames, qualifications: [String]) {
            self.names = names
            self.qualifications = qualifications
        }

        init(from decoder: any Decoder) throws {
            try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
            let container = try decoder.container(keyedBy: CodingKeys.self)
            names = try container.decode(StoredNames.self, forKey: .names)
            qualifications = try container.decode([String].self, forKey: .qualifications)
        }
    }

    /// The names of a trade: the shown one, and both of a man and a woman or neither.
    struct StoredNames: Codable, Equatable {
        let shown: String
        let masculine: String?
        let feminine: String?

        private enum CodingKeys: String, CodingKey, CaseIterable { case shown, masculine, feminine }

        init(_ names: TradeNames) {
            shown = names.shown
            masculine = names.gendered?.masculine
            feminine = names.gendered?.feminine
        }

        init(from decoder: any Decoder) throws {
            try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
            let container = try decoder.container(keyedBy: CodingKeys.self)
            shown = try container.decode(String.self, forKey: .shown)
            masculine = try container.decodeIfPresent(String.self, forKey: .masculine)
            feminine = try container.decodeIfPresent(String.self, forKey: .feminine)
        }

        var names: TradeNames {
            var gendered: GenderedName?
            if let masculine, let feminine { gendered = GenderedName(masculine: masculine, feminine: feminine) }
            return TradeNames(shown: shown, gendered: gendered, aliases: [])
        }

        var isValid: Bool {
            (masculine == nil) == (feminine == nil)
                && [shown, masculine, feminine].compactMap { $0 }.allSatisfy(CoachSessionFileV1.isID)
        }
    }
}
