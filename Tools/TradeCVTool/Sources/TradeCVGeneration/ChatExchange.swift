import Foundation

// MARK: - The request and the reply

/// A message of a chat request.
public struct ChatMessage: Sendable, Equatable {
    public enum Role: String, Sendable, Equatable {
        case system, user, assistant
    }

    public let role: Role
    public let content: String

    public init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

/// The tokens a call used, as the provider counted them.
public struct Usage: Sendable, Equatable {
    public let inputTokens: Int
    public let outputTokens: Int

    public init(inputTokens: Int, outputTokens: Int) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }
}

/// The chat completions form that many providers share: the request body, and what the run reads in a reply.
public enum ChatExchange {
    /// The longest provider message the run prints.
    public static let messageCharacters = 200

    /// A text of the provider or of the connection cut to `messageCharacters`: the one cut the run prints.
    public static func cut(_ text: String) -> String {
        String(text.prefix(messageCharacters))
    }

    /// The body of a request: the model, the output limit and the messages in order.
    public static func body(model: String, messages: [ChatMessage], maxTokens: Int) -> Data {
        JSONValue.object([
            "model": .string(model), "max_tokens": .integer(maxTokens),
            "messages": .array(messages.map { .object(["role": .string($0.role.rawValue), "content": .string($0.content)]) }),
        ]).encoded()
    }

    /// The text of the first choice, or nil when the reply is not in the form.
    public static func content(of body: Data) -> String? {
        JSONValue.parsed(body)?.object?["choices"]?.array?.first?.object?["message"]?.object?["content"]?.string
    }

    /// The token counts, or nil unless the reply gives both as whole numbers of 0 or more.
    public static func usage(of body: Data) -> Usage? {
        guard let usage = JSONValue.parsed(body)?.object?["usage"]?.object,
              let input = usage["prompt_tokens"]?.integer, let output = usage["completion_tokens"]?.integer,
              input >= 0, output >= 0 else { return nil }
        return Usage(inputTokens: input, outputTokens: output)
    }

    /// What the provider said of a refused request: the error's message, or the body as text. The key is masked, the
    /// text is on one line and cut to `messageCharacters`. Only the exact key is masked: a provider that echoes the key
    /// changed (cut, encoded or in pieces) is not caught, so the key must never be sent anywhere a provider could echo it
    /// other than the authorization header.
    public static func providerMessage(of body: Data, hiding key: APIKey) -> String {
        let object = JSONValue.parsed(body)?.object
        let error = object?["error"]
        let said = error?.object?["message"]?.string ?? error?.string ?? object?["message"]?.string
            ?? String(decoding: body, as: UTF8.self)
        let shown = printable(said, hiding: key)
        return shown.isEmpty ? "no message" : cut(shown)
    }

    /// A text of the provider or of the connection as a line the run may print: the key masked, every control
    /// character a space, the ends trimmed.
    public static func printable(_ text: String, hiding key: APIKey) -> String {
        let masked = key.value.isEmpty ? text : text.replacingOccurrences(of: key.value, with: APIKey.mask)
        let scalars = masked.unicodeScalars.map { $0.properties.isControlLike ? " " : Character($0) }
        return String(scalars).trimmingCharacters(in: .whitespaces)
    }
}
