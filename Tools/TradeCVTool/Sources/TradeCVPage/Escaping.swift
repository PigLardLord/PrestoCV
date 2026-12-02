/// Text for HTML. Every value that comes from a CV, a person's answers, a norm list or a verdict goes through here, so
/// that none can open a tag or leave an attribute.
enum Escaping {
    /// The text with `&`, `<`, `>`, `"` and `'` as character references: safe in an element and in a quoted attribute.
    static func html(_ text: String) -> String {
        var escaped = ""
        // By scalar, not by Character: a combining mark after `<` or `&` makes one Character that no case would match.
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": escaped += "&amp;"
            case "<": escaped += "&lt;"
            case ">": escaped += "&gt;"
            case "\"": escaped += "&quot;"
            case "'": escaped += "&#39;"
            default: escaped.unicodeScalars.append(scalar)
            }
        }
        return escaped
    }

    /// JSON for a `script` element that holds data: a `<` becomes the six characters
    /// `\u003c`, so no text of a value can close the element or open a comment in it. The result is still the same JSON.
    static func jsonInScript(_ json: String) -> String {
        json.replacingOccurrences(of: "<", with: "\\u003c")
    }

    /// The address when it is an `http` or `https` one, so that a link never runs a script.
    static func link(_ address: String) -> String? {
        let lowered = address.lowercased()
        return lowered.hasPrefix("https://") || lowered.hasPrefix("http://") ? address : nil
    }
}
