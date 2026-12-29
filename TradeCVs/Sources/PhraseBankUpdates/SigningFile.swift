import Foundation
import TradeCVs

// MARK: - The signing file

/// Why a signing file is refused, whole.
public enum SigningFileRefusal: Error, Sendable, Equatable {
    /// The file or its payload breaks its form, or the payload may not come after the last signed manifest.
    case message(BankRefusal)
    /// It holds a file its payload does not name at that place.
    case unnamedFile
    /// A file is not the one its entry names, or the bank's reader refuses it.
    case file(BankHash, BankFileRefusal)
    /// A file is not written in the one form of `PhraseBankFile.written()`: it may hold a key twice.
    case otherForm(BankHash)
    /// A file the payload names is neither here nor in the last signed manifest.
    case missingFile(BankHash)
}

/// What goes to the phone to be signed (ADR 0048, section 8): a manifest's payload, with every file that the last signed
/// manifest of its epoch does not name.
///
/// **The form,** format 1, is JSON on one line with no space, its keys in this order, each required and no other known:
///
///     {"format":1,"payload":"<the manifest's payload>","files":[{"sha256":"<64 hex>","content":"<base64>"}, …]}
///
/// `payload` is exactly the text to sign, in the form of `BankManifestContent.payload`. `files` stand in the payload's
/// order, each once; `content` is the file's bytes in canonical base64. The whole is at most `BankLimits.signingFile`.
/// The reader takes only bytes that the writer would make, so a publication has one signing file.
public struct SigningFile: Sendable, Equatable {
    /// A file with the entry that names it.
    public struct Content: Sendable, Equatable {
        public let entry: BankEntry
        public let bytes: Data
        public let file: PhraseBankFile
    }

    public let manifest: BankManifestContent
    /// The payload as the message to sign.
    public let message: UnsignedBankMessage
    /// In the payload's order.
    public let files: [Content]

    // MARK: Making and writing one

    /// The signing file of a manifest that comes after `last`, with the bytes `read` gives for each file `last` lacks.
    public init(
        of manifest: BankManifestContent, after last: BankManifest?, cryptography: some BankCryptography,
        read: (BankEntry) -> Data?
    ) throws(SigningFileRefusal) {
        let signed = Set(last?.files.map(\.hash) ?? [])
        var files: [(BankHash, Data)] = []
        for entry in manifest.files where !signed.contains(entry.hash) {
            guard let bytes = read(entry) else { throw .missingFile(entry.hash) }
            files.append((entry.hash, bytes))
        }
        try self.init(manifest, files, cryptography)
        guard written().count <= BankLimits.signingFile else { throw .message(.tooLarge) }
    }

    public func written() -> Data {
        let contents = files.map {
            BankJSON.object([
                "\"sha256\":\"\($0.entry.hash.hex)\"", "\"content\":\"\($0.bytes.base64EncodedString())\"",
            ])
        }
        return Data(BankJSON.object([
            "\"format\":1", "\"payload\":\(BankJSON.string(manifest.payload))", "\"files\":\(BankJSON.array(contents))",
        ]).utf8)
    }

    // MARK: Reading one

    /// Reads a signing file strictly: its size, its form, its payload, and each file against its entry with the bank's
    /// reader and its text rule. What may be signed next is `check(epoch:after:signed:)`'s.
    /// - Parameter fileLimit: the most bytes of a file of the bank, `BankLimits.file`.
    public init(
        _ bytes: Data, fileLimit: Int = BankLimits.file, cryptography: some BankCryptography
    ) throws(SigningFileRefusal) {
        let manifest: BankManifestContent
        var files: [(BankHash, Data)] = []
        do throws(BankRefusal) {
            guard bytes.count <= BankLimits.signingFile else { throw .tooLarge }
            let fields = try JSONFields(try StrictJSON.value(of: bytes), keys: ["format", "payload", "files"])
            _ = try fields.integer("format", in: 1...1)
            manifest = try BankManifestContent(payload: try fields.string("payload"), fileLimit: fileLimit)
            for element in try fields.array("files", atMost: BankLimits.entries) {
                let file = try JSONFields(element, keys: ["sha256", "content"])
                guard let content = Envelope.base64(try file.string("content")) else { throw .field("content") }
                files.append((try file.hash("sha256"), content))
            }
        } catch {
            throw .message(error)
        }
        try self.init(manifest, files, cryptography)
        guard written() == bytes else { throw .message(.syntax) }
    }

    private init(
        _ manifest: BankManifestContent, _ files: [(BankHash, Data)], _ cryptography: some BankCryptography
    ) throws(SigningFileRefusal) {
        do throws(BankRefusal) {
            message = try UnsignedBankMessage(manifest.payload, as: .manifest)
        } catch {
            throw .message(error)
        }
        var rest = manifest.files[...]
        var contents: [Content] = []
        for (hash, bytes) in files {
            guard let index = rest.firstIndex(where: { $0.hash == hash }) else { throw .unnamedFile }
            let entry = rest[index]
            rest = rest[(index + 1)...]
            let file: PhraseBankFile
            do throws(BankFileRefusal) {
                file = try entry.file(from: bytes, cryptography: cryptography)
            } catch {
                throw .file(hash, error)
            }
            guard file.written() == bytes else { throw .otherForm(hash) }
            contents.append(Content(entry: entry, bytes: bytes, file: file))
        }
        self.manifest = manifest
        self.files = contents
    }

    // MARK: What may be signed

    /// Whether a key of `epoch` whose last signed manifest is `last` may sign this one: `BankManifestContent.check`, and
    /// every file it names is here or in `last`.
    public func check(
        epoch: Int, after last: BankManifest?, signed: HighestRevisions
    ) throws(SigningFileRefusal) {
        do throws(BankRefusal) {
            try manifest.check(epoch: epoch, after: last, signed: signed)
        } catch {
            throw .message(error)
        }
        let known = Set(files.map(\.entry.hash)).union(last?.files.map(\.hash) ?? [])
        if let entry = manifest.files.first(where: { !known.contains($0.hash) }) { throw .missingFile(entry.hash) }
    }
}
