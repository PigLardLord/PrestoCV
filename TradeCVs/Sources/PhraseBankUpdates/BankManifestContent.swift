import Foundation
import TradeCVs

// MARK: - What a manifest says

/// The payload of a manifest (ADR 0048, section 2), read or to be signed. Of the readers, only the app that signs and
/// the tool that publishes make one from text that nobody has signed; a device takes a `BankManifest`.
public struct BankManifestContent: Sendable, Equatable {
    public let epoch: Int
    public let version: Int
    /// The fingerprint of the epoch's manifest before this one; nil exactly at version 1.
    public let previous: BankHash?
    /// The commit of the data repository that the files were built from.
    public let source: String
    /// Newest first within a market and part.
    public let files: [BankEntry]

    /// A manifest to be signed, held to every rule of the reading.
    public init(
        epoch: Int, version: Int, previous: BankHash?, source: String, files: [BankEntry],
        fileLimit: Int = BankLimits.file
    ) throws(BankRefusal) {
        let payload = Self.payload(epoch: epoch, version: version, previous: previous, source: source, files: files)
        try self.init(payload: payload, fileLimit: fileLimit)
    }

    /// Reads a payload that is written in the one form of `payload`; any other text is refused.
    public init(payload: String, fileLimit: Int = BankLimits.file) throws(BankRefusal) {
        // Bounds what is parsed.
        _ = try UnsignedBankMessage(payload, as: .manifest)
        try self.init(try StrictJSON.value(of: payload.utf8), fileLimit: fileLimit)
        guard self.payload.utf8.elementsEqual(payload.utf8) else { throw .syntax }
    }

    init(_ json: JSONValue, fileLimit: Int) throws(BankRefusal) {
        let fields = try JSONFields(json, keys: ["format", "epoch", "version", "previous", "source", "files"])
        _ = try fields.integer("format", in: 1...1)
        epoch = try fields.integer("epoch", in: BankLimits.numbers)
        version = try fields.integer("version", in: BankLimits.numbers)
        if version == 1 {
            guard try fields.value("previous") == .null else { throw .field("previous") }
            previous = nil
        } else {
            previous = try fields.hash("previous")
        }
        source = try fields.string("source", where: { BankHash.isHex($0, digits: 40) })
        files = try BankEntry.list(in: fields, fileLimit: fileLimit)
    }

    /// The payload in its one written form: the keys in a fixed order and no space, so the same manifest is the same
    /// bytes at every run.
    public var payload: String {
        Self.payload(epoch: epoch, version: version, previous: previous, source: source, files: files)
    }

    private static func payload(
        epoch: Int, version: Int, previous: BankHash?, source: String, files: [BankEntry]
    ) -> String {
        BankJSON.object([
            "\"format\":1", "\"epoch\":\(epoch)", "\"version\":\(version)",
            "\"previous\":" + (previous.map { "\"\($0.hex)\"" } ?? "null"),
            "\"source\":\(BankJSON.string(source))", "\"files\":\(BankJSON.array(files.map(\.json)))",
        ])
    }

    // MARK: What may be signed next

    /// Whether a key of `epoch` whose last signed manifest is `last`, nil for a new key, may sign this one (section 3,
    /// rows 1 and 2): the next version after it, naming its fingerprint, and every file that `last` has not above the
    /// revisions the key signed.
    /// - Parameter signed: the highest revisions of every manifest of the key, none for a new one.
    public func check(epoch: Int, after last: BankManifest?, signed: HighestRevisions) throws(BankRefusal) {
        guard self.epoch == epoch, last.map({ $0.epoch == epoch }) ?? true else { throw .epoch }
        guard version == (last?.version ?? 0) + 1 else { throw .field("version") }
        guard previous == last?.fingerprint else { throw .field("previous") }
        try BankEntry.check(files, after: last?.files ?? [], signed: signed)
    }

    /// The entries' rules after every one signed before, by whatever key: `BankEntry.check(_:after:signed:)`.
    public func checkEntries(after signed: [BankEntry]) throws(BankRefusal) {
        try BankEntry.check(files, after: signed, signed: HighestRevisions(of: signed))
    }
}

// MARK: - The list of the approved files

/// `approved.json` of the data repository, the only source of what a manifest lists (ADR 0048, section 8). Its entries
/// are those of a manifest, under the same rules, in one order: by market, by part, newest first.
public struct ApprovedBankFiles: Sendable, Equatable {
    public let files: [BankEntry]

    public init(_ files: [BankEntry]) throws(BankRefusal) {
        self.files = Self.sorted(files)
        guard files.count <= BankLimits.entries else { throw .field("files") }
        try BankEntry.check(self.files)
    }

    /// Reads the list strictly, in any order and with any space, since a person may edit it.
    public init(_ json: Data, fileLimit: Int = BankLimits.file) throws(BankRefusal) {
        guard json.count <= BankLimits.manifest else { throw .tooLarge }
        let fields = try JSONFields(try StrictJSON.value(of: json), keys: ["format", "files"])
        _ = try fields.integer("format", in: 1...1)
        files = Self.sorted(try BankEntry.list(in: fields, fileLimit: fileLimit))
    }

    /// The list with an entry a line, so that a pull request shows each on its own.
    public func written() -> Data {
        let lines = files.map(\.json).joined(separator: ",\n")
        return Data("{\"format\":1,\"files\":[\n\(lines)\n]}\n".utf8)
    }

    /// Whether a manifest that lists these files may come after the signed ones, as `BankManifestContent.checkEntries`.
    public func check(after signed: [BankEntry]) throws(BankRefusal) {
        try BankEntry.check(files, after: signed, signed: HighestRevisions(of: signed))
    }

    /// Whether the key in use may list these files after its last manifest, as `BankManifestContent.check`.
    public func check(after last: BankManifest?, signed: HighestRevisions) throws(BankRefusal) {
        try BankEntry.check(files, after: last?.files ?? [], signed: signed)
    }

    private static func sorted(_ files: [BankEntry]) -> [BankEntry] {
        files.sorted { ($0.market, $0.part, $1.revision) < ($1.market, $1.part, $0.revision) }
    }
}

// MARK: - The entries

extension BankEntry {
    /// The market and part, whose entries stand newest first.
    var place: String { Self.place(market, part) }
    static func place(_ market: String, _ part: String) -> String { market + "/" + part }

    var json: String {
        BankJSON.object([
            "\"market\":\(BankJSON.string(market))", "\"part\":\(BankJSON.string(part))", "\"revision\":\(revision)",
            "\"schema\":\(schema)", "\"sha256\":\"\(hash.hex)\"", "\"bytes\":\(bytes)",
        ])
    }

    static func list(in fields: JSONFields, fileLimit: Int) throws(BankRefusal) -> [BankEntry] {
        var files: [BankEntry] = []
        for file in try fields.array("files", atMost: BankLimits.entries) {
            files.append(try BankEntry(file, fileLimit: fileLimit))
        }
        try check(files)
        return files
    }

    /// The rules between entries: no hash twice, and the entries of a market and part newest first.
    static func check(_ files: [BankEntry]) throws(BankRefusal) {
        var hashes: Set<BankHash> = []
        var revisions: [String: Int] = [:]
        for file in files {
            guard hashes.insert(file.hash).inserted else { throw .field("sha256") }
            let newer = revisions.updateValue(file.revision, forKey: file.place)
            guard newer.map({ $0 > file.revision }) ?? true else { throw .field("revision") }
        }
    }

    /// The rules between entries and those listed before: an entry never changes for the same hash, and a file not
    /// listed before has a revision above every one signed for its market and part.
    static func check(
        _ files: [BankEntry], after listed: [BankEntry], signed: HighestRevisions
    ) throws(BankRefusal) {
        var byHash: [BankHash: BankEntry] = [:]
        for entry in listed { byHash[entry.hash] = entry }
        for entry in files {
            if let before = byHash[entry.hash] {
                guard before == entry else { throw .field("revision") }
            } else {
                guard !signed.reaches(entry) else { throw .field("revision") }
            }
        }
    }
}
