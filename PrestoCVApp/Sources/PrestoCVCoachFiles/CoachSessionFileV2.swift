import Foundation
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// The file of a coach's session with texts written and not sent (#1042), schema 2 (R12): the session whole as schema 1
/// has it, and each text with its question, and its language when that is not the CV's. A session with none is a file
/// of schema 1, as version 1.2 wrote it, so 1.2 reads it; one of schema 2 is to 1.2 a file of a newer app, which it
/// says it cannot open and leaves as it is, answers and all.
///
/// Decoding is strict, as that of schema 1: no key is unknown, there is a text at least, each is the only one of its
/// question or added to a multiple pick, is not blank and is within the cap. One of a question this app does not know
/// is ignored.
struct CoachSessionFileV2: Codable, Equatable {
    static let version = 2
    /// The UTF-8 bytes of the longest text kept: far more than an answer may have, since a text is cut to size only
    /// before it is sent. A longer one is left out of the file, so that it never costs the answers.
    static let maxTextBytes = 65_536

    let schemaVersion: Int
    let session: CoachSessionFileV1
    let unsent: [Entry]

    struct Entry: Codable, Equatable {
        let question: String
        let text: String
        let language: String?
        /// True for words added to a multiple pick; no key for the text of the field.
        let added: Bool?

        private enum CodingKeys: String, CodingKey, CaseIterable { case question, text, language, added }

        init(_ unsent: UnsentText, of question: QuestionID, added: Bool?) {
            self.question = question.stored; text = unsent.text; language = unsent.leftIn?.tag; self.added = added
        }

        init(from decoder: any Decoder) throws {
            try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
            let container = try decoder.container(keyedBy: CodingKeys.self)
            question = try container.decode(String.self, forKey: .question)
            text = try container.decode(String.self, forKey: .text)
            // A null is refused: a text in the CV's language has one form, no key
            language = container.contains(.language) ? try container.decode(String.self, forKey: .language) : nil
            added = container.contains(.added) ? try container.decode(Bool.self, forKey: .added) : nil
            guard added != false else {
                throw DecodingError.dataCorruptedError(forKey: .added, in: container, debugDescription: "false")
            }
        }
    }

    private enum CodingKeys: String, CodingKey, CaseIterable { case schemaVersion, session, unsent }

    init(from decoder: any Decoder) throws {
        try CoachSessionFileV1.refuseUnknownKeys(in: decoder, known: CodingKeys.allCases.map(\.stringValue))
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        session = try container.decode(CoachSessionFileV1.self, forKey: .session)
        unsent = try container.decode([Entry].self, forKey: .unsent)
    }

    /// Nil for a session with no text to keep.
    init?(_ pending: PendingCoachSession) {
        unsent = pending.unsent.sorted { $0.key.stored < $1.key.stored }.flatMap { id, unsent in
            [unsent.field].compactMap { $0 }.map { Entry($0, of: id, added: nil) }
                + unsent.added.map { Entry($0, of: id, added: true) }
        }.filter { Self.fits($0.text) }
        guard !unsent.isEmpty else { return nil }
        schemaVersion = Self.version
        session = CoachSessionFileV1(pending)
    }

    /// The texts by question, or `invalid`.
    func texts() throws(CoachSessionFileV1.Invalid) -> [QuestionID: Unsent] {
        let fields = unsent.filter { $0.added == nil }
        guard !unsent.isEmpty, unsent.count <= CoachSessionFileV1.maxEntries,
              Set(fields.map(\.question)).count == fields.count,
              let written = CoachSessionFileV1.language(session.language) else { throw .invalid }
        var texts: [QuestionID: Unsent] = [:]
        for entry in unsent {
            let left = entry.language.flatMap(CoachSessionFileV1.language)
            guard CoachSessionFileV1.isQuestionID(entry.question), Self.fits(entry.text),
                  (left == nil) == (entry.language == nil), left?.primary != written.primary else { throw .invalid }
            guard let id = QuestionID(stored: entry.question) else { continue }
            let text = UnsentText(text: entry.text, leftIn: left)
            let read = texts[id]
            texts[id] = entry.added == nil
                ? Unsent(field: text, added: read?.added ?? [])
                : Unsent(field: read?.field, added: (read?.added ?? []) + [text])
        }
        return texts
    }

    private static func fits(_ text: String) -> Bool {
        text.utf8.count <= maxTextBytes && text.contains { !$0.isWhitespace }
    }
}

/// The session's file in the schema its contents need: the oldest that holds them, so that the released app reads what
/// it can.
enum CoachSessionFile: Equatable {
    case v1(CoachSessionFileV1)
    case v2(CoachSessionFileV2)

    static let newestVersion = CoachSessionFileV2.version

    /// What a file holds, in the coach's terms.
    struct Contents {
        let session: CoachSessionFileV1.Contents
        let unsent: [QuestionID: Unsent]
    }

    init(_ pending: PendingCoachSession) {
        self = CoachSessionFileV2(pending).map(Self.v2) ?? .v1(CoachSessionFileV1(pending))
    }

    func encoded() throws -> Data {
        let encoder = CoachSessionFileV1.encoder()
        return switch self {
        case .v1(let file): try encoder.encode(file)
        case .v2(let file): try encoder.encode(file)
        }
    }

    /// The file and its contents, read the one strict way.
    static func decode(_ data: Data) throws(CoachSessionFileV1.Invalid) -> (file: Self, contents: Contents) {
        guard CoachFileBytes.schema(of: data) == CoachSessionFileV2.version else {
            let (file, contents) = try CoachSessionFileV1.decode(data)
            return (.v1(file), Contents(session: contents, unsent: [:]))
        }
        let file: CoachSessionFileV2
        do {
            file = try CoachSessionFileV1.decoder().decode(CoachSessionFileV2.self, from: data)
        } catch {
            throw .notACoachFile
        }
        return (.v2(file), Contents(session: try file.session.contents(), unsent: try file.texts()))
    }
}
