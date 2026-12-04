import TradeCVs

// MARK: - Where the lines of a generated CV come from

/// An occupation of the material: the open source it comes from and its address there.
public struct Occupation: Sendable, Equatable {
    /// `ESCO`, `O*NET` or `ROME`.
    public let source: String
    public let uri: String

    public init(source: String, uri: String) {
        self.source = source
        self.uri = uri
    }
}

/// The provenance of a line is the model's claim, so the run checks it: a line is taken from an occupation of the
/// material (origin ESCO, O*NET or ROME, source that occupation's URI), or written by the model (origin `model`, source
/// `model`). The origin `written` is for lines a person wrote and is never the model's.
enum LineSources {
    /// The most of a source a fault quotes.
    private static let shownCharacters = 40

    static func faults(of cv: TradeCV, occupations: [Occupation]) -> [String] {
        var faults: [String] = []
        for band in cv.summary {
            faults += band.sentences.compactMap { fault(of: $0, at: "summary.\(band.band.rawValue).\($0.id)", occupations) }
        }
        faults += cv.roles.compactMap { fault(of: $0, at: "roles.\($0.id)", occupations) }
        faults += cv.skills.compactMap { fault(of: $0, at: "skills.\($0.id)", occupations) }
        return faults
    }

    private static func fault(of line: Line, at place: String, _ occupations: [Occupation]) -> String? {
        switch line.origin {
        case .written:
            return "\(place) origin: \"written\" is no origin of a generated CV: use ESCO, O*NET, ROME or model"
        case .model:
            guard line.source != "model" else { return nil }
            return "\(place) source: a line of the origin model has the source \"model\""
        case .esco, .onet, .rome:
            let listed = occupations.contains { $0.source == line.origin.rawValue && $0.uri == line.source }
            guard !listed else { return nil }
            return "\(place) source: \"\(String(line.source.prefix(shownCharacters)))\" is not a \(line.origin.rawValue) "
                + "occupation of the material: give the URI of one, or the origin model"
        }
    }
}
