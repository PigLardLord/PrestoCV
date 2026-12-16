import Foundation

// MARK: - What the model is asked

/// A reply the check refused, sent back with its faults so that the next reply mends them.
public struct Retry: Sendable, Equatable {
    /// The reply as the model wrote it.
    public let previousReply: String
    /// One line per fault: `place kind: reason`, or `path: reason` when the reply was not the form.
    public let faults: [String]

    public init(previousReply: String, faults: [String]) {
        self.previousReply = previousReply
        self.faults = faults
    }
}

/// The prompt of a generation: the rules of the form, the material of one trade and market, and a refused reply sent
/// back. A change of the rules is a new `version`, which every CV written with them records.
public enum Prompt {
    public static let version = "trade-cv-2"

    /// The rules: the form of schema version 1 and what the check refuses.
    public static let system = """
        You write the whole CV of one trade for one market, as one JSON object and nothing else: no text before or \
        after it, no code fence. The CV holds typical lines of the trade, never a fact about a person.

        The object has exactly these keys:
        - "schemaVersion": 1.
        - "trade" and "market": as in the material.
        - "language": the language tag of the market ("it" for it-IT, "de" for de-DE, "en" for en-GB and en-IE, "es" \
        for es-ES, "fr" for fr-FR, "pt" for pt-PT). Every wording is in that language.
        - "vocabulary": the material's vocabulary, unchanged: "slots", "flags", "roles" and "employerTypes".
        - "summary": three entries, one per band, in this order: {"band": "junior"}, {"band": "experienced"}, \
        {"band": "senior"}, each with "sentences", a list of lines.
        - "roles": lines that describe the work of the trade, typical duties and what a person did in it.
        - "skills": lines of the trade's skills and tools.
        - "norms": entries copied from the material's norms, each {"list", "id", "title"} exactly as given; none \
        other, and none named inside a wording.
        - "provenance": {"promptVersion": "", "date": "", "inputsHash": ""}. The command fills it.

        A line is {"id", "forms", "requires", "origin", "source"}:
        - "id": short and unique in the CV, such as "s1", "r1", "k1".
        - "forms": exactly three wordings of the line: three different ways to say the same sentence, duty or skill, \
        none adding anything the others do not say. A wording is {"neutral": text}, or {"masculine": text, \
        "feminine": text} when the language has no neutral way to say it; such a pair counts as one wording. Write a \
        neutral wording wherever the language allows.
        - "requires": what the person must have stated for the line to be printed, each "flag:x", "role:x" or \
        "had:x" with x from the vocabulary's flags, roles or employerTypes; a leading "!" negates it. Empty for a \
        line every person of the trade can print.
        - "origin": "ESCO", "O*NET" or "ROME" for a line taken from that occupation of the material, with "source" \
        its URI; "model" for a line you wrote, with "source" "model".

        The check refuses a CV that breaks any of these rules:
        - A wording states no fact. It has no digit and no name: no number, place, brand, company, person or date. \
        Where a fact of the person belongs, write {slot} with a slot of the vocabulary, such as {anni}; use no \
        other slot.
        - Outside German, a capital letter starts a sentence and nowhere else.
        - Every summary sentence, role line and skill line has exactly three wordings that say the same thing in \
        different words.
        - No two lines printed together repeat each other: a wording of one line shares few words with any wording \
        of another line. The three wordings of one line may share words.
        - The CV of a trade must not read the same as another: vary the wordings, keep them plain and short.
        """

    /// The messages of a request: the rules, the material, and, for a retry, the refused reply with its faults.
    public static func messages(material: String, retry: Retry?) -> [ChatMessage] {
        var messages = [
            ChatMessage(role: .system, content: system),
            ChatMessage(role: .user, content: "The material of the trade and the market, as JSON:\n" + material),
        ]
        if let retry {
            let faults = retry.faults.map { "- \($0)\n" }.joined()
            messages.append(ChatMessage(role: .assistant, content: retry.previousReply))
            messages.append(ChatMessage(
                role: .user,
                content: "The check refused that reply for these faults:\n" + faults
                    + "Write the whole CV again as one JSON object, with every fault mended and nothing else changed."))
        }
        return messages
    }
}
