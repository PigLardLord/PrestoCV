import Foundation
import CVDesignCatalog

/// In-memory `DesignStore` for tests.
public actor InMemoryDesignStore: DesignStore {
    var designs: [String: ValidatedDesign] = [:]
    var origins: [String: DesignOrigin] = [:]
    public init() {}
    @discardableResult public func save(_ design: ValidatedDesign) async throws -> ImportSave {
        guard origins[design.manifest.id] != .bundled else { return .keptBundled }
        designs[design.manifest.id] = design
        origins[design.manifest.id] = .imported
        return .saved
    }
    public func saveIfNewer(_ design: ValidatedDesign) async throws -> ConditionalSave {
        let id = design.manifest.id
        guard let installed = designs[id] else { designs[id] = design; origins[id] = .bundled; return .installed }
        guard origins[id] == .bundled else { return .keptImported }
        guard design.manifest.version > installed.manifest.version else { return .keptInstalled }
        designs[id] = design
        return .upgraded
    }
    public func design(id: String) async throws -> ValidatedDesign? { designs[id] }
    public func installedDesigns() async throws -> [DesignManifest] { designs.values.map(\.manifest).sorted { $0.id < $1.id } }
    public func installedOrigins() async throws -> [String: DesignOrigin] { origins }
    public func adoptAsBundled(_ design: ValidatedDesign) async throws -> Bool {
        let id = design.manifest.id
        guard designs[id] == design, origins[id] != .imported else { return false }
        origins[id] = .bundled
        return true
    }
    public func replaceBundled(_ design: ValidatedDesign) async throws -> Bool {
        let id = design.manifest.id
        guard designs[id] != nil, origins[id] == .bundled else { return false }
        designs[id] = design
        return true
    }
}

public struct DesignStoreContractFailure: Error, Equatable, CustomStringConvertible {
    public let description: String
}

/// The behaviour every `DesignStore` adapter shares (R10). `verify` needs an empty store.
public enum DesignStoreContract {
    public static func verify(_ store: any DesignStore) async throws {
        func check(_ holds: Bool, _ rule: String) throws(DesignStoreContractFailure) {
            if !holds { throw DesignStoreContractFailure(description: rule) }
        }
        let clean = try design(id: "clean", preview: true), bold = try design(id: "bold", forms: everyOtherForm)
        let cleanV2 = try design(id: "clean", version: "2.0.0", css: ".cv-entry-title{font-weight:600}")

        try check(await store.installedDesigns().isEmpty, "an empty store lists no designs")
        try check(await store.design(id: "clean") == nil, "an empty store has no design")
        try check(await store.installedOrigins().isEmpty, "an empty store has no origins")
        try check(await store.save(clean) == .saved, "a save of an identifier no design has saves the design")
        try check(await store.design(id: "clean") == clean, "a saved design comes back unchanged, preview included")
        try check(await store.installedOrigins() == ["clean": .imported], "a saved design is recorded as imported")
        try await store.save(bold)
        try check(await store.design(id: "bold") == bold && bold.stylesheet.forms == everyOtherForm,
                  "a saved design comes back with the forms its manifest names (#644, #1052, #469)")
        try check(await store.installedDesigns() == [bold.manifest, clean.manifest], "designs are listed by id")
        try await store.save(cleanV2)
        try check(await store.design(id: "clean") == cleanV2, "saving an id again replaces the design")
        try check(await store.installedDesigns() == [bold.manifest, cleanV2.manifest], "a replaced design is listed once")
        for id in ["unknown", "", "../clean", "Clean", "clean\n", "clean/../clean"] {
            try check(await store.design(id: id) == nil, "no design for the identifier \(id.debugDescription)")
        }

        // A conditional save compares and writes in one step, and versions are compared by number.
        let unknown = try design(id: "unknown")
        let first = try design(id: "fresh", version: "1.0.9"), later = try design(id: "fresh", version: "1.0.10", css: ".cv-entry-title{font-weight:600}")
        let sameVersion = try design(id: "fresh", version: "1.0.10", css: ".cv-skill{font-weight:700}")
        try check(await store.saveIfNewer(first) == .installed, "a conditional save of an identifier no design has installs the design")
        try check(await store.design(id: "fresh") == first, "an installed design comes back unchanged")
        try check(await store.saveIfNewer(later) == .upgraded, "a conditional save of a newer version replaces the installed design")
        try check(await store.design(id: "fresh") == later, "an upgraded design comes back unchanged")
        try check(await store.saveIfNewer(sameVersion) == .keptInstalled, "a conditional save of the same version keeps the installed design")
        try check(await store.design(id: "fresh") == later, "a kept design is not replaced")
        try check(await store.saveIfNewer(first) == .keptInstalled, "a conditional save of an older version keeps the installed design")
        try check(await store.design(id: "fresh") == later, "a design is never replaced by an older one")
        try check(await store.installedDesigns() == [bold.manifest, cleanV2.manifest, later.manifest], "a conditional save lists a design once")
        try check(await store.installedOrigins() == ["bold": .imported, "clean": .imported, "fresh": .bundled],
                  "a conditional save records the design as bundled, and an upgrade keeps the origin")

        // A conditional save is the sync's: it never replaces a design that an import saved, whatever its version.
        let mine = try design(id: "mine"), bundledNewer = try design(id: "mine", version: "9.0.0", css: ".cv-skill{font-weight:700}")
        try await store.save(mine)
        try check(await store.saveIfNewer(bundledNewer) == .keptImported, "a conditional save keeps an imported design, even an older one")
        try check(await store.design(id: "mine") == mine, "a kept imported design is not replaced")
        try check(await store.installedOrigins()["mine"] == .imported, "a kept imported design stays imported")

        // Adopting records an installed design as bundled only when its version matches and no import made it.
        try check(await store.adoptAsBundled(mine) == false, "an imported design is not adopted")
        try check(await store.installedOrigins()["mine"] == .imported, "an imported design stays imported")
        try check(await store.adoptAsBundled(later) == true, "a design equal to the installed one, which is recorded as bundled, counts as adopted")
        try check(await store.adoptAsBundled(first) == false, "a design of another version is not adopted")
        try check(await store.adoptAsBundled(sameVersion) == false, "a design of the same version and other content is not adopted")
        try check(await store.adoptAsBundled(unknown) == false, "a design that is not installed is not adopted")
        try check(await store.design(id: "unknown") == nil, "adopting a design that is not installed installs nothing")
        try check(await store.installedOrigins() == ["bold": .imported, "clean": .imported, "fresh": .bundled, "mine": .imported],
                  "adopting changes no origin that is recorded")

        // A save is the import's: it never replaces a design recorded as bundled, whatever its version.
        let shipped = try design(id: "shipped"), shadow = try design(id: "shipped", version: "999999999.0.0", css: ".cv-skill{font-weight:700}")
        try check(await store.saveIfNewer(shipped) == .installed, "a conditional save installs a bundled design")
        try check(await store.save(shadow) == .keptBundled, "an import never replaces a bundled design")
        try check(await store.design(id: "shipped") == shipped, "a kept bundled design is not replaced")
        try check(await store.installedOrigins()["shipped"] == .bundled, "a kept bundled design stays bundled")
        try check(await store.save(mine) == .saved, "an import replaces a design an import made")

        // A repair replaces a design recorded as bundled whatever the versions, and nothing else.
        let fixed = try design(id: "fixed"), fixedOlder = try design(id: "fixed", version: "0.5.0", css: ".cv-skill{font-weight:700}")
        let fixedNewer = try design(id: "fixed", version: "3.0.0", css: ".cv-entry-title{font-weight:600}")
        let fixedSame = try design(id: "fixed", css: ".cv-entry-title{font-weight:600}")
        try check(await store.replaceBundled(fixed) == false, "a design that is not installed is not replaced")
        try check(await store.design(id: "fixed") == nil, "replacing a design that is not installed installs nothing")
        try check(await store.saveIfNewer(fixed) == .installed, "a conditional save installs the design to repair")
        try check(await store.replaceBundled(fixedNewer) == true, "a bundled design is replaced by a newer version")
        try check(await store.design(id: "fixed") == fixedNewer, "a replaced design comes back unchanged")
        try check(await store.replaceBundled(fixedOlder) == true, "a bundled design is replaced by an older version")
        try check(await store.design(id: "fixed") == fixedOlder, "an older design replaced the newer one")
        try check(await store.replaceBundled(fixedSame) == true, "a bundled design is replaced by the same version")
        try check(await store.design(id: "fixed") == fixedSame, "the same version replaced the content")
        try check(await store.installedDesigns().filter { $0.id == "fixed" } == [fixedSame.manifest], "a replaced design is listed once")
        try check(await store.installedOrigins()["fixed"] == .bundled, "a replaced design stays bundled")
        try check(await store.replaceBundled(bundledNewer) == false, "an imported design is not replaced")
        try check(await store.design(id: "mine") == mine, "a design that is not replaced comes back unchanged")
        try check(await store.installedOrigins()["mine"] == .imported, "a design that is not replaced stays imported")
    }

    /// Forms that are none of the first ones, so a store that drops one is found.
    public static var everyOtherForm: MarkupForms {
        var forms = MarkupForms()
        forms.entryHead = .twoLines; forms.header = .contactsBeside; forms.sectionTitle = .marked
        forms.descriptions = .bulleted; forms.inlineLists = .commas; forms.layout = .sideColumn([.skills, .languages])
        return forms
    }

    /// A design as the validator accepts it; `preview` adds a PNG preview, which is stored too.
    public static func design(id: String, version: String = "1.0.0", css: String = ".cv-name{color:var(--color-primary)}",
                              preview: Bool = false, defaultPalette: NamedPalette = .ink, defaultFonts: FontScheme = .system,
                              forms: MarkupForms = MarkupForms()) throws -> ValidatedDesign {
        try DesignPackageValidator().validate(package(id: id, version: version, css: css, preview: preview,
                                                      defaultPalette: defaultPalette, defaultFonts: defaultFonts,
                                                      forms: forms))
    }

    /// The raw bytes of a design package, valid unless the arguments make it invalid. The first form of each
    /// markup is written as no key, as the bundled designs that keep it write it.
    public static func package(id: String, version: String = "1.0.0", css: String = ".cv-name{color:var(--color-primary)}",
                               preview: Bool = false, defaultPalette: NamedPalette = .ink, defaultFonts: FontScheme = .system,
                               forms: MarkupForms = MarkupForms()) throws -> Data {
        var manifest: [String: Any] = ["id": id, "name": id, "version": version, "description": "",
                                       "defaultPalette": defaultPalette.rawValue, "defaultFonts": defaultFonts.rawValue,
                                       "markupContract": MarkupContract.version]
        let named = try JSONSerialization.jsonObject(with: JSONEncoder().encode(forms)) as? [String: Any]
        manifest.merge(named ?? [:]) { $1 }
        var object: [String: Any] = ["manifest": manifest, "cssContent": css]
        if preview { object["previewImageBase64"] = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x2A]).base64EncodedString() }
        return try JSONSerialization.data(withJSONObject: object)
    }
}
