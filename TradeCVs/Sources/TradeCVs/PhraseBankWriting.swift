import Foundation

// MARK: - Writing a file of the phrase bank

extension PhraseBankFile {
    /// The file in its one written form, the bytes that are published and signed (ADR 0048, section 8): the keys in a
    /// fixed order, no space outside a text, no key that may be left out, the printed names by their tokens, and the
    /// lines in the order the trades first offer them. The same file gives the same bytes on every platform, and
    /// `decoded(from:)` reads them as this file. Whoever publishes or signs a file compares its bytes with these, since
    /// the reader does not see a key given twice.
    public func written() -> Data {
        var fields = [
            "\"schema\":\(Self.schema)", "\"market\":\(BankJSON.string(market.rawValue))",
            "\"part\":\(BankJSON.string(part.rawValue))", "\"minimumBuild\":\(minimumBuild)",
            "\"trades\":\(BankJSON.array(trades.map(\.json)))",
        ]
        if !qualificationNames.isEmpty {
            let names = qualificationNames.sorted { $0.key < $1.key }
            fields.append("\"qualificationNames\":" + BankJSON.object(names.map {
                "\(BankJSON.string($0.key)):\(BankJSON.string($0.value))"
            }))
        }
        fields.append("\"lines\":\(BankJSON.array(lines.map(\.json)))")
        return Data(BankJSON.object(fields).utf8)
    }

    /// Every line of the file once, in the order the trades first offer them.
    public var lines: [BankLine] {
        var seen: Set<String> = []
        return trades.flatMap(\.lines).filter { seen.insert($0.id).inserted }
    }
}

private extension BankTrade {
    var json: String {
        let gendered = names.gendered.map {
            ["\"masculine\":\(BankJSON.string($0.masculine))", "\"feminine\":\(BankJSON.string($0.feminine))"]
        }
        let written = ["\"shown\":\(BankJSON.string(names.shown))"] + (gendered ?? [])
            + ["\"aliases\":\(BankJSON.strings(names.aliases))"]
        var fields = [
            "\"id\":\(BankJSON.string(id))", "\"names\":\(BankJSON.object(written))",
            "\"occupations\":\(BankJSON.strings(occupations))",
        ]
        if let needs { fields.append("\"needs\":\(BankJSON.string(needs))") }
        if let closeTrade { fields.append("\"closeTrade\":\(BankJSON.string(closeTrade))") }
        fields.append("\"qualifications\":\(BankJSON.strings(qualifications))")
        fields.append("\"lines\":\(BankJSON.strings(lines.map(\.id)))")
        return BankJSON.object(fields)
    }
}

private extension BankLine {
    var json: String {
        var fields = [
            "\"id\":\(BankJSON.string(id))", "\"section\":\(BankJSON.string(section.rawValue))",
            "\"texts\":\(BankJSON.strings(texts))",
        ]
        if !gendered.isEmpty {
            fields.append("\"gendered\":" + BankJSON.array(gendered.map {
                BankJSON.object(["\"m\":\(BankJSON.string($0.masculine))", "\"f\":\(BankJSON.string($0.feminine))"])
            }))
        }
        if let needs { fields.append("\"needs\":\(BankJSON.string(needs))") }
        if machine { fields.append("\"machine\":true") }
        fields.append("\"source\":\(BankJSON.string(source))")
        return BankJSON.object(fields)
    }
}

/// JSON written in one way. An encoder of a library may escape or order otherwise in another version, and the bytes are
/// what is hashed and signed.
public enum BankJSON {
    /// A text in quotes, with only what JSON makes escape escaped.
    public static func string(_ text: String) -> String {
        var written = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": written += "\\\""
            case "\\": written += "\\\\"
            case "\n": written += "\\n"
            case "\u{0}"..<" ":
                let digits = String(scalar.value, radix: 16)
                written += "\\u" + String(repeating: "0", count: 4 - digits.count) + digits
            default: written.unicodeScalars.append(scalar)
            }
        }
        return written + "\""
    }

    /// Elements that are JSON already.
    public static func array(_ elements: [String]) -> String { "[" + elements.joined(separator: ",") + "]" }

    /// Members that are written already, each a key and its value.
    public static func object(_ members: [String]) -> String { "{" + members.joined(separator: ",") + "}" }

    static func strings(_ texts: [String]) -> String { array(texts.map(string)) }
}
