import Foundation

// MARK: - The provider and the model

/// A key named by reference, `secret://<name>`: the config holds the name, the secrets bundle holds the key.
public struct SecretReference: Sendable, Equatable, CustomStringConvertible {
    public let name: String

    public init(name: String) {
        self.name = name
    }

    public static let scheme = "secret://"

    public var description: String { Self.scheme + name }
}

/// The provider a run asks, read from a config file outside the repository: its endpoint, the model, its prices and the
/// reference of its key. The provider and the model are values of the file, never of the code.
public struct ModelConfig: Sendable, Equatable {
    /// A chat completions endpoint (a JSON body of model, messages and max_tokens), over https.
    public let endpoint: URL
    public let model: String
    public let prices: Prices
    public let key: SecretReference

    public init(endpoint: URL, model: String, prices: Prices, key: SecretReference) {
        self.endpoint = endpoint
        self.model = model
        self.prices = prices
        self.key = key
    }

    private static let fields = [
        "endpoint", "model", "inputPricePerMillionTokensUSD", "outputPricePerMillionTokensUSD", "key",
    ]

    /// The most a price may be per million tokens: a higher one is a typo, and it would stop every call at the cap.
    private static let highestPrice = 1_000_000.0

    /// Reads a config. A refusal starts with the field it names and never repeats the value of `key`.
    public static func decoded(from data: Data) throws(GenerationError) -> ModelConfig {
        guard let object = JSONValue.parsed(data)?.object else {
            throw GenerationError(message: "the config is not a JSON object")
        }
        if let unknown = object.keys.sorted().first(where: { !fields.contains($0) }) {
            throw GenerationError(message: "\(FieldName.shown(unknown)): the config has no such field")
        }
        return ModelConfig(
            endpoint: try endpoint(object["endpoint"]), model: try model(object["model"]),
            prices: Prices(
                inputPerMillionUSD: try price(object["inputPricePerMillionTokensUSD"], field: "inputPricePerMillionTokensUSD"),
                outputPerMillionUSD: try price(
                    object["outputPricePerMillionTokensUSD"], field: "outputPricePerMillionTokensUSD")),
            key: try reference(object["key"]))
    }

    private static func endpoint(_ value: JSONValue?) throws(GenerationError) -> URL {
        guard let text = value?.string, let components = URLComponents(string: text), components.scheme == "https",
              let host = components.host, !host.isEmpty, components.user == nil, components.password == nil,
              let url = components.url else {
            throw GenerationError(message: "endpoint: give an https URL with a host and no user or password")
        }
        return url
    }

    private static func model(_ value: JSONValue?) throws(GenerationError) -> String {
        guard let text = value?.string, !text.isEmpty, !text.unicodeScalars.contains(where: \.properties.isControlLike) else {
            throw GenerationError(message: "model: give the model's name as text")
        }
        return text
    }

    private static func price(_ value: JSONValue?, field: String) throws(GenerationError) -> Double {
        guard let price = value?.double, price.isFinite, price > 0, price <= highestPrice else {
            throw GenerationError(message: "\(field): give the US dollars per million tokens as a number above 0")
        }
        return price
    }

    /// The reference of the key. The refusal never repeats the value: a plain key is the mistake it refuses.
    private static func reference(_ value: JSONValue?) throws(GenerationError) -> SecretReference {
        guard let text = value?.string, text.hasPrefix(SecretReference.scheme) else {
            throw GenerationError(message: "key: give a reference to the secrets bundle, \(SecretReference.scheme)<name>")
        }
        let name = String(text.dropFirst(SecretReference.scheme.count))
        guard FieldName.isName(name) else {
            throw GenerationError(
                message: "key: the name after \(SecretReference.scheme) holds letters, digits, dots, dashes and underscores")
        }
        return SecretReference(name: name)
    }
}

/// A name of a field or a secret as a refusal may show it.
enum FieldName {
    /// Letters, digits, dots, dashes and underscores, at most 64.
    static func isName(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 64 && text.unicodeScalars.allSatisfy {
            $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "._-".unicodeScalars.contains($0))
        }
    }

    /// The longest unknown field a refusal shows: a key is longer, and a file may hold anything as a field.
    static let shownCharacters = 32

    /// An unknown field, shown when it is a short name and as a marker otherwise.
    static func shown(_ field: String) -> String {
        isName(field) && field.count <= shownCharacters ? field : "a field whose name is not a short name"
    }
}

extension Unicode.Scalar.Properties {
    /// A control character or a line or paragraph separator: nothing a single line of a terminal should hold.
    var isControlLike: Bool {
        generalCategory == .control || generalCategory == .lineSeparator || generalCategory == .paragraphSeparator
            || generalCategory == .format
    }
}
