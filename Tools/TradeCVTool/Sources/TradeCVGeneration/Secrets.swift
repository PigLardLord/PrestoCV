import Foundation

// MARK: - The key of the provider

/// The key the provider asks for. It goes into the authorization header of a request and nowhere else: printed,
/// reflected or interpolated, it shows a mask.
public struct APIKey: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let value: String

    public init(value: String) {
        self.value = value
    }

    /// What every print of a key shows.
    public static let mask = "<secret>"

    public var description: String { Self.mask }
    public var debugDescription: String { Self.mask }
    public var customMirror: Mirror { Mirror(self, children: [], displayStyle: .struct) }
}

/// The secrets bundle: a JSON object of names and keys, in a file outside the repository that the run is pointed to.
public enum SecretBundle {
    /// The key a reference names. A refusal names the reference, never a value of the bundle nor another name in it.
    public static func resolve(_ reference: SecretReference, in bundle: Data) throws(GenerationError) -> APIKey {
        guard let names = JSONValue.parsed(bundle)?.object else {
            throw GenerationError(message: "\(reference): the secrets bundle is not a JSON object")
        }
        guard let value = names[reference.name]?.string else {
            throw GenerationError(message: "\(reference): the secrets bundle has no text under that name")
        }
        // A header value holds printable ASCII only: a line break would split the header, a space would end the key.
        guard !value.isEmpty, value.unicodeScalars.allSatisfy({ (0x21...0x7E).contains($0.value) }) else {
            throw GenerationError(
                message: "\(reference): the key holds a character a header cannot carry, such as a space or a line break")
        }
        return APIKey(value: value)
    }
}
