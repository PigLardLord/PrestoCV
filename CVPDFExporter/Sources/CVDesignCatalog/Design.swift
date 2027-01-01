import Foundation

public struct DesignManifest: Codable, Sendable, Equatable {
    public var id: String, name: String, version: DesignVersion, description: String
    /// The palette and the font scheme the design uses when a design choice names none, or names one the catalog does
    /// not know.
    public var defaultPalette: NamedPalette, defaultFonts: FontScheme
    /// Version of the markup contract the design's CSS was written for (ADR 0011).
    public var markupContract: Int
    /// The form of an entry's head the design's CSS was written for (#644): `stacked` unless the manifest names another.
    public var entryHead: EntryHead
    /// Where the design's CSS expects the sections (#469): `single`, one column, unless the manifest names another.
    public var layout: PageLayout
    public init(id: String, name: String, version: DesignVersion, description: String, defaultPalette: NamedPalette, defaultFonts: FontScheme,
                markupContract: Int = MarkupContract.version, entryHead: EntryHead = .stacked,
                layout: PageLayout = .single) {
        self.id = id; self.name = name; self.version = version; self.description = description
        self.defaultPalette = defaultPalette; self.defaultFonts = defaultFonts; self.markupContract = markupContract
        self.entryHead = entryHead; self.layout = layout
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, version, description, defaultPalette, defaultFonts, markupContract, entryHead, layout, sideSections
    }

    /// A manifest that names no entry head has the stacked one, and one that names no layout has one column: the only
    /// forms before the keys existed.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id), name: try c.decode(String.self, forKey: .name),
                  version: try c.decode(DesignVersion.self, forKey: .version),
                  description: try c.decode(String.self, forKey: .description),
                  defaultPalette: try c.decode(NamedPalette.self, forKey: .defaultPalette),
                  defaultFonts: try c.decode(FontScheme.self, forKey: .defaultFonts),
                  markupContract: try c.decode(Int.self, forKey: .markupContract),
                  entryHead: try c.decodeIfPresent(EntryHead.self, forKey: .entryHead) ?? .stacked,
                  layout: try Self.layout(in: c))
    }

    private static func layout(in c: KeyedDecodingContainer<CodingKeys>) throws -> PageLayout {
        let (layout, violations) = PageLayout.read(try c.decodeIfPresent(String.self, forKey: .layout),
                                                   sideSections: try c.decodeIfPresent([String].self, forKey: .sideSections))
        guard let layout else {
            throw DecodingError.dataCorruptedError(forKey: .layout, in: c, debugDescription: violations.map(\.description).joined(separator: "; "))
        }
        return layout
    }

    /// The stacked head and the single column are written as no key, so a design stored before the keys existed is
    /// written as it was.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(name, forKey: .name); try c.encode(version, forKey: .version)
        try c.encode(description, forKey: .description); try c.encode(defaultPalette, forKey: .defaultPalette)
        try c.encode(defaultFonts, forKey: .defaultFonts); try c.encode(markupContract, forKey: .markupContract)
        if entryHead != .stacked { try c.encode(entryHead, forKey: .entryHead) }
        if let sideSections = layout.sideSections {
            try c.encode(layout.name, forKey: .layout); try c.encode(sideSections, forKey: .sideSections)
        }
    }
    /// The one rule for design identifiers: lowercase ASCII letters, digits and hyphens, 1–64 characters. Stores use it
    /// before touching storage, so an identifier can never name a path.
    public static func isValidID(_ id: String) -> Bool { id.fullyMatches(#"[a-z0-9-]{1,64}"#) }
    /// A name is one line of 1–80 Unicode scalars that is not only white space.
    public static func isValidName(_ name: String) -> Bool {
        isClean(name, maxScalars: 80, allowingNewlines: false) && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    /// A description is 0–500 Unicode scalars, and may span lines.
    public static func isValidDescription(_ description: String) -> Bool { isClean(description, maxScalars: 500, allowingNewlines: true) }
    /// Within the bound, with no control character (a newline only where allowed), no line or paragraph separator
    /// (U+2028, U+2029: a renderer breaks the line there, and a description's only break is `\n`) and no explicit
    /// bidirectional embedding, override or isolate (U+202A–U+202E, U+2066–U+2069): none can reorder the text around it.
    /// The directional marks U+200E, U+200F and U+061C stay: a right-to-left name may need them.
    private static func isClean(_ text: String, maxScalars: Int, allowingNewlines: Bool) -> Bool {
        var count = 0
        for scalar in text.unicodeScalars {
            count += 1
            if count > maxScalars { return false }
            if scalar.properties.generalCategory == .control && !(allowingNewlines && scalar == "\n") { return false }
            if scalar == "\u{2028}" || scalar == "\u{2029}" { return false }
            if (0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value) { return false }
        }
        return true
    }
}

public enum DesignPackageViolation: Equatable, Sendable, CustomStringConvertible {
    case tooLarge(Int), malformed(String), unknownKeys([String]), containsHTML, invalidID(String), invalidName, invalidVersion(String),
         invalidDescription, unknownPalette(String), unknownFontScheme(String), unknownEntryHead(String), unknownLayout(String),
         unknownSideSection(String), repeatedSideSection(String), noSideSections, sideSectionsWithoutSideColumn,
         unsupportedContract(Int),
         css(String), invalidPreview(String)
    public var description: String {
        switch self {
        case .tooLarge(let n): "package too large: \(n) bytes"
        case .malformed(let r): "malformed package: \(r)"
        case .unknownKeys(let keys): "unknown keys (\(keys.count)): " + keys.prefix(16).map(Self.excerpt).joined(separator: ", ") + (keys.count > 16 ? ", …" : "")
        case .containsHTML: "package ships HTML"
        case .invalidID(let id): "invalid id \(Self.excerpt(id))"
        case .invalidName: "invalid name"
        case .invalidVersion(let v): "invalid version \(Self.excerpt(v))"
        case .invalidDescription: "invalid description"
        case .unknownPalette(let id): "unknown palette \(Self.excerpt(id))"
        case .unknownFontScheme(let id): "unknown font scheme \(Self.excerpt(id))"
        case .unknownEntryHead(let form): "unknown entry head \(Self.excerpt(form))"
        case .unknownLayout(let layout): "unknown layout \(Self.excerpt(layout))"
        case .unknownSideSection(let kind) where MarkupContract.sectionKinds.contains(kind):
            "a section too long for the side column: \(Self.excerpt(kind))"
        case .unknownSideSection(let kind): "unknown side section \(Self.excerpt(kind))"
        case .repeatedSideSection(let kind): "side section named twice: \(Self.excerpt(kind))"
        case .noSideSections: "a side column without the sections it holds (sideSections)"
        case .sideSectionsWithoutSideColumn: "side sections without a side column"
        case .unsupportedContract(let v): "unsupported markup contract \(v)"
        case .css(let reason): "stylesheet rejected: \(reason)"
        case .invalidPreview(let r): "invalid preview: \(r)"
        }
    }

    /// At most 64 Unicode scalars of the text a package supplied, quoted and escaped to ASCII (`\n`, `\u{202E}`), and `…`
    /// when cut: a description must not carry a whole package, or raw control and bidirectional characters, into a log
    /// or a screen. The associated values keep the full text.
    private static func excerpt(_ text: String) -> String {
        let quoted = "\"" + text.unicodeScalars.prefix(64).map { $0.escaped(asASCII: true) }.joined() + "\""
        return text.unicodeScalars.dropFirst(64).isEmpty ? quoted : quoted + "…"
    }
}

/// What `DesignPackageValidator.claimedIdentifier(in:)` found in a package.
public enum ClaimedIdentifier: Equatable, Sendable {
    /// The manifest has a valid identifier.
    case identifier(String)
    /// The manifest was read, and its `id` is missing, not a string or not a valid identifier: the package names none.
    case noIdentifier
    /// The package cannot be looked at: it is over the validator's size cap, or it is not a JSON object with a `manifest`
    /// object.
    case uninspectable
}

/// A design that passed every check. Only the validator creates one.
public struct ValidatedDesign: Sendable, Equatable {
    public let manifest: DesignManifest
    public let stylesheet: ValidatedStylesheet
    public let previewPNG: Data?
}

/// Anti-corruption layer for design packages (R8). Works on the raw bytes: size first, then a strict
/// decode (unknown keys and any `htmlContent` key are rejected), then id, name, version, description, default palette
/// and font scheme, entry head, layout, contract, CSS and preview.
public struct DesignPackageValidator: Sendable {
    public var maxBytes: Int, maxPreviewBytes: Int
    public init(maxBytes: Int = 512 * 1024, maxPreviewBytes: Int = 256 * 1024) { self.maxBytes = maxBytes; self.maxPreviewBytes = maxPreviewBytes }

    static let packageKeys: Set<String> = ["manifest", "cssContent", "previewImageBase64"]
    static let manifestKeys: Set<String> = ["id", "name", "version", "description", "defaultPalette", "defaultFonts", "markupContract",
                                            "entryHead", "layout", "sideSections", "author", "price"]

    /// The manifest as the package writes it. The version and the identifiers of the defaults stay strings until the
    /// catalog has checked them, so a violation can name the text.
    private struct RawManifest: Decodable {
        let id: String, name: String, version: String, description: String
        let defaultPalette: String, defaultFonts: String
        let markupContract: Int
        /// Optional: a manifest that names none has the stacked head.
        let entryHead: String?
        /// Optional: a manifest that names none has one column.
        let layout: String?
        /// The kinds of section beside: only with the side column, which needs it.
        let sideSections: [String]?
    }

    /// What a package claims as its identifier, read without validating the rest of it. The catalog reserves with it the
    /// identifier of every bundled package, also of one that fails validation. The answer tells a package that names no
    /// identifier from one that cannot be looked at: the first can never be installed under any identifier, the second
    /// may name any identifier once it is repaired.
    public func claimedIdentifier(in data: Data) -> ClaimedIdentifier {
        guard data.count <= maxBytes else { return .uninspectable }
        let parsed: Any
        do { parsed = try JSONSerialization.jsonObject(with: data) } catch { return .uninspectable }
        guard let object = parsed as? [String: Any], let manifest = object["manifest"] as? [String: Any] else { return .uninspectable }
        guard let id = manifest["id"] as? String, DesignManifest.isValidID(id) else { return .noIdentifier }
        return .identifier(id)
    }

    public func validate(_ data: Data) throws(DesignPackageRejected) -> ValidatedDesign {
        guard data.count <= maxBytes else { throw DesignPackageRejected(violations: [.tooLarge(data.count)]) }
        let parsed: Any
        do { parsed = try JSONSerialization.jsonObject(with: data) } catch { throw DesignPackageRejected(violations: [.malformed("not JSON")]) }
        guard let object = parsed as? [String: Any], let manifestObject = object["manifest"] as? [String: Any] else {
            throw DesignPackageRejected(violations: [.malformed("not a design package")])
        }
        var violations: [DesignPackageViolation] = []
        if object.keys.contains("htmlContent") { violations.append(.containsHTML) }
        let unknown = Set(object.keys).subtracting(Self.packageKeys).subtracting(["htmlContent"])
            .union(Set(manifestObject.keys).subtracting(Self.manifestKeys).map { "manifest." + $0 })
        if !unknown.isEmpty { violations.append(.unknownKeys(unknown.sorted())) }
        guard JSONSerialization.isValidJSONObject(manifestObject) else {   // on Darwin, an invalid object raises an exception no `catch` sees
            throw DesignPackageRejected(violations: violations + [.malformed("manifest")])
        }
        let raw: RawManifest
        do { raw = try JSONDecoder().decode(RawManifest.self, from: JSONSerialization.data(withJSONObject: manifestObject)) }
        catch { throw DesignPackageRejected(violations: violations + [.malformed("manifest")]) }
        // An optional key is absent or has a value: an explicit null names no form, so it is as malformed as a number.
        let forms = [("entryHead", raw.entryHead == nil), ("layout", raw.layout == nil), ("sideSections", raw.sideSections == nil)]
        if forms.contains(where: { key, isNull in isNull && manifestObject.keys.contains(key) }) {
            throw DesignPackageRejected(violations: violations + [.malformed("manifest")])
        }
        guard let css = object["cssContent"] as? String else { throw DesignPackageRejected(violations: violations + [.malformed("cssContent")]) }
        if !DesignManifest.isValidID(raw.id) { violations.append(.invalidID(raw.id)) }
        if !DesignManifest.isValidName(raw.name) { violations.append(.invalidName) }
        let version = DesignVersion(raw.version)
        if version == nil { violations.append(.invalidVersion(raw.version)) }
        if !DesignManifest.isValidDescription(raw.description) { violations.append(.invalidDescription) }
        let palette = NamedPalette(rawValue: raw.defaultPalette)
        if palette == nil { violations.append(.unknownPalette(raw.defaultPalette)) }
        let fonts = FontScheme(rawValue: raw.defaultFonts)
        if fonts == nil { violations.append(.unknownFontScheme(raw.defaultFonts)) }
        let entryHead = raw.entryHead.map { EntryHead(rawValue: $0) } ?? .stacked
        if entryHead == nil, let named = raw.entryHead { violations.append(.unknownEntryHead(named)) }
        let (layout, layoutViolations) = PageLayout.read(raw.layout, sideSections: raw.sideSections)
        violations += layoutViolations
        if raw.markupContract != MarkupContract.version { violations.append(.unsupportedContract(raw.markupContract)) }
        var stylesheet: ValidatedStylesheet?
        do throws(CSSRejection) {
            stylesheet = ValidatedStylesheet(css: try CSSPolicy.canonical(css), entryHead: entryHead ?? .stacked,
                                             layout: layout ?? .single)
        } catch { violations.append(.css(error.reason)) }
        var preview: Data?
        if let base64 = object["previewImageBase64"] {
            if let b = base64 as? String, let png = Data(base64Encoded: b), png.count <= maxPreviewBytes,
               png.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { preview = png }
            else { violations.append(.invalidPreview("not a PNG within \(maxPreviewBytes) bytes")) }
        }
        guard violations.isEmpty, let version, let palette, let fonts, let entryHead, let layout, let stylesheet else {
            throw DesignPackageRejected(violations: violations)
        }
        let manifest = DesignManifest(id: raw.id, name: raw.name, version: version, description: raw.description,
                                      defaultPalette: palette, defaultFonts: fonts, markupContract: raw.markupContract,
                                      entryHead: entryHead, layout: layout)
        return ValidatedDesign(manifest: manifest, stylesheet: stylesheet, previewPNG: preview)
    }
}

/// Where an installed design came from. The store records it, outside the package: a package is untrusted, so it
/// cannot say what it is.
public enum DesignOrigin: Sendable, Equatable, CaseIterable {
    /// Installed by `SyncBundledDesigns`, from the designs that ship with the app.
    case bundled
    /// Installed by `InstallDesign`, from a package someone supplied.
    case imported
}

/// What `DesignStore.save` did.
public enum ImportSave: Equatable, Sendable {
    /// The design was saved: no design had the identifier, or the installed one was an import or had no recorded origin.
    case saved
    /// The installed design is recorded as bundled: nothing was written, whatever the versions.
    case keptBundled
}

/// What `DesignStore.saveIfNewer` did.
public enum ConditionalSave: Equatable, Sendable {
    /// No design had the identifier: the design was saved.
    case installed
    /// The installed design had an older version: the design replaced it.
    case upgraded
    /// The installed design has the same or a newer version: nothing was written.
    case keptInstalled
    /// The installed design is not one the sync installed (an import, or one with no recorded origin, which counts as
    /// an import): nothing was written, whatever the versions.
    case keptImported
}

/// Stores validated designs, and records where each came from. Owned by the catalog (R3); adapters live in
/// CVDesignCatalogFileStore and test support, and pass `DesignStoreContract`. Saving an identifier again replaces its design.
public protocol DesignStore: Sendable {
    /// Saves a design that an import installs, and records its origin as `imported`. It never replaces a design recorded
    /// as bundled, whatever the versions: the store checks that under its lock, and says so (`keptBundled`).
    @discardableResult func save(_ design: ValidatedDesign) async throws -> ImportSave
    /// Saves a design that the sync installs, and records its origin as `bundled`. It saves only if no design has its
    /// identifier or the installed one has an older version, and says which.
    /// The comparison and the write are one step under the store's lock, so a design saved meanwhile by another caller
    /// is never replaced by an older one. When the installed design is kept, nothing is written.
    func saveIfNewer(_ design: ValidatedDesign) async throws -> ConditionalSave
    /// nil only when no design has this identifier; a stored design that cannot be read is an error (R7).
    func design(id: String) async throws -> ValidatedDesign?
    /// The stored designs' manifests, ordered by identifier.
    func installedDesigns() async throws -> [DesignManifest]
    /// The origins the store has recorded, by identifier, for the designs it lists. A design with no recorded origin
    /// (one installed before origins were recorded) is absent.
    func installedOrigins() async throws -> [String: DesignOrigin]
    /// Records the installed design as `bundled`, when it equals `design` (identifier, version and content) and has no
    /// recorded origin (one installed before origins were recorded). It is one step under the store's lock, and writes
    /// only the record. Returns whether the installed design equals `design` and is now recorded as bundled: false when
    /// no design has the identifier, the installed one differs from `design` in any way, or an import made it.
    func adoptAsBundled(_ design: ValidatedDesign) async throws -> Bool
    /// Replaces the installed design with `design`, whatever the versions, and records its origin as `bundled`. It is
    /// the sync's repair: it replaces even a design whose package cannot be read. It replaces only a design recorded as
    /// bundled, and the store checks that under its lock. Returns whether it replaced: false, with nothing written, when
    /// no design has the identifier, or the installed one is an import or has no recorded origin.
    func replaceBundled(_ design: ValidatedDesign) async throws -> Bool
}

/// Proves that a design renders a fixture document without losing content (ADR 0011). Owned by the
/// catalog, implemented downstream by CVRendering (the allowed Rendering → Catalog edge).
public protocol DesignRenderingGate: Sendable {
    func verify(_ design: ValidatedDesign) async throws
}

/// Outbound port, owned by the catalog (R3). Raw bytes: validation happens in the catalog, not the source.
///
/// Precondition: a source returns the same packages for the life of the process. The bundled one reads `Bundle.module`,
/// which does not change while the app runs. The import's early refusal of a bundled identifier relies on it, and the
/// store's lock refuses an import over an identifier it records as bundled.
public protocol BundledDesignSource: Sendable {
    func bundledPackages() async throws -> [(name: String, data: Data)]
}

/// A design's CSS once the policy accepted it, with the form of entry head and the layout it was written for, which the
/// builder emits: they never part. Only the validator can create one (internal init), so rendering cannot receive unvalidated CSS:
/// R8 enforced by the type system.
public struct ValidatedStylesheet: Sendable, Equatable {
    public let css: String
    public let entryHead: EntryHead
    public let layout: PageLayout
    init(css: String, entryHead: EntryHead, layout: PageLayout) {
        self.css = css; self.entryHead = entryHead; self.layout = layout
    }
}

/// How the builder lays out the head of an experience, education or certification entry, which a design's manifest
/// chooses (`entryHead`) and its CSS is written for (#644). The markup is in reading order, which is the order of the
/// PDF's text whatever the design does.
public enum EntryHead: String, Sendable, Equatable, CaseIterable, Codable {
    /// The title, the organisation, the place and the dates, each a block of its own, in that order. Every design that
    /// names no form.
    case stacked
    /// Two lines: the title with the dates, then the organisation and the place joined by a middle dot. The markup is in
    /// that order, so the text reads the title, the dates, the organisation, the place.
    case twoLines
}

public struct DesignPackageRejected: Error, Equatable { public let violations: [DesignPackageViolation] }

/// A palette colour: only `#RRGGBB` can exist, so it is safe to write into CSS.
public struct HexColor: Sendable, Equatable {
    public let value: String
    public init?(_ value: String) {
        guard value.fullyMatches(#"#[0-9A-Fa-f]{6}"#) else { return nil }
        self.value = value
    }
    /// A colour written in the source, known to be `#RRGGBB`. Only `NamedPalette` uses it; everything else goes
    /// through the checked initialiser.
    fileprivate init(known value: String) { self.value = value }
    /// The red, green and blue of the colour, each from 0 to 1.
    public var channels: (red: Double, green: Double, blue: Double) {
        let hex = Array(value.dropFirst())
        func channel(_ k: Int) -> Double { Double(Int(String(hex[k...k + 1]), radix: 16) ?? 0) / 255 }
        return (channel(0), channel(2), channel(4))
    }
    /// WCAG relative luminance.
    var luminance: Double {
        func linear(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let c = channels
        return 0.2126 * linear(c.red) + 0.7152 * linear(c.green) + 0.0722 * linear(c.blue)
    }
    public func contrast(with other: HexColor) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

/// Only readable palettes exist: text and primary each on background ≥ 4.5:1, the WCAG level for ordinary text.
/// Designs can colour text of any size with either variable (a 9pt date or link in primary), so both need it.
public struct Palette: Sendable, Equatable {
    public let primary: HexColor, text: HexColor, background: HexColor
    public init?(primary: HexColor, text: HexColor, background: HexColor) {
        guard text.contrast(with: background) >= 4.5, primary.contrast(with: background) >= 4.5 else { return nil }
        self.primary = primary; self.text = text; self.background = background
    }
    /// A palette written in the source, known to pass the contrast rule. Only `NamedPalette` uses it, and its tests
    /// build every case again through the checked initialiser.
    fileprivate init(known primary: HexColor, text: HexColor, background: HexColor) {
        self.primary = primary; self.text = text; self.background = background
    }
    public var customProperties: String {
        ":root{--color-primary:\(primary.value);--color-text:\(text.value);--color-background:\(background.value)}"
    }
}

/// The palettes a design choice can name: a closed set, named after colours and never after a design. The raw value is
/// the identifier a `DesignChoice` stores. Each one passes the `Palette` contrast rule.
public enum NamedPalette: String, Sendable, CaseIterable, Codable {
    case ink, slate, ocean, plum
    public var palette: Palette {
        switch self {
        case .ink: Self.palette("#000000", text: "#000000", background: "#FFFFFF")
        case .slate: Self.palette("#2C3E50", text: "#2C3E50", background: "#FFFFFF")
        case .ocean: Self.palette("#1E40AF", text: "#1F2937", background: "#E0E7FF")
        case .plum: Self.palette("#6B46C1", text: "#1F2937", background: "#FEF3C7")
        }
    }
    private static func palette(_ primary: String, text: String, background: String) -> Palette {
        Palette(known: HexColor(known: primary), text: HexColor(known: text), background: HexColor(known: background))
    }
}

/// Font stacks are a closed set of system families; designs refer to them only through variables. The raw value is
/// the identifier a `DesignChoice` stores.
public enum FontScheme: String, Sendable, CaseIterable, Codable {
    case system, serif, rounded
    public var customProperties: String {
        let stack = switch self {
        case .system: "-apple-system,system-ui,Helvetica,Arial,sans-serif"
        case .serif: "Georgia,'Times New Roman',serif"
        case .rounded: "ui-rounded,-apple-system,system-ui,sans-serif"
        }
        return ":root{--font-body:\(stack);--font-heading:\(stack)}"
    }
}

extension String {
    /// Whole-string match. `^…$` would accept a trailing newline (and U+2028), `\z` does not.
    func fullyMatches(_ pattern: String) -> Bool {
        range(of: "^(?:" + pattern + ")\\z", options: .regularExpression) != nil
    }
}
