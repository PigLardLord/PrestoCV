import Foundation
import PrestoCVLegacyLeftovers

/// Where the new app keeps its files, decided here and nowhere else (R4, ADR 0008). The root is a folder of its own,
/// `PrestoCVNext`, under Application Support: never the legacy `PrestoCV/CVs`, whose flat `cv_<uuid>.json` files the
/// one-time importer reads (ADR 0022) and which the new store must not mix with.
struct AppPaths: Equatable, Sendable {
    enum Failure: Error, Equatable, Sendable { case storeUnavailable }

    /// The folder of everything the app keeps
    let root: URL
    /// The folder of what may be lost with the app: the copies of a trace and the PDFs of an export made to share
    let temporary: URL
    /// The folder that holds the copies made to share: the temporary folder, or a fixture's own. A launch removes the
    /// copies left there, so two storages in one process must not share it.
    let shares: URL

    init(root: URL, temporary: URL, shares: URL? = nil) {
        self.root = root
        self.temporary = temporary
        self.shares = shares ?? temporary
    }

    /// The CVs, one file each
    var store: URL { root.appendingPathComponent("Store", isDirectory: true) }
    /// The installed designs: their store makes its own folders inside, on the launch's first sync
    var designs: URL { root.appendingPathComponent("Designs", isDirectory: true) }
    /// The mark that the person asked not to see the report of the released app's import again (`LegacyReportMarker`)
    var legacyReportOff: URL { root.appendingPathComponent("LegacyReportOff", isDirectory: false) }
    /// The count of the PDFs saved or sent and the version that asked for a rating (`RatingRecordFile`)
    var ratingRecord: URL { root.appendingPathComponent("RatingRecord", isDirectory: false) }
    /// The record of the support file (ADR 0043), in a folder of its own that its store makes on the first event
    var record: URL {
        root.appendingPathComponent("Support", isDirectory: true).appendingPathComponent("record.json", isDirectory: false)
    }
    /// The run marker (ADR 0043 section 7), in a folder of its own and not the record's: Clear on the support screen removes
    /// the record's folder, and must not remove the marker of a run in use
    var runMarker: URL {
        root.appendingPathComponent("Run", isDirectory: true).appendingPathComponent("phase", isDirectory: false)
    }
    /// The coach's session closed halfway and its quarantine (#874), made by its store at the first save
    var coach: URL { root.appendingPathComponent("Coach", isDirectory: true) }
    /// The signed messages and the files of the phrase bank that came from our site (ADR 0048), made by their
    /// stores at the first write, which only a refresh does
    var phraseBank: URL { root.appendingPathComponent("PhraseBank", isDirectory: true) }
    /// The runs of the trace, made by its store on the first run the gate lets through
    var trace: URL { root.appendingPathComponent("Diagnostics", isDirectory: true) }
    /// The copies of a run made to share
    var traceShare: URL { shares.appendingPathComponent("DiagnosticsShare", isDirectory: true) }
    /// The PDFs written for an export's share, each in a folder of its own; the next launch removes what is left
    var exportShare: URL { shares.appendingPathComponent("ExportShare", isDirectory: true) }
    /// The copies of the support file that a mail attaches or the share sheet sends (#621), each in a folder of its own; the
    /// next launch removes what is left
    var supportShare: URL { shares.appendingPathComponent("SupportShare", isDirectory: true) }

    /// Makes the root and the store; making them again changes nothing. It waits for the file system, so it runs off the
    /// main actor (R19) while the app shows that it is loading.
    @concurrent func create() async throws(Failure) {
        do {
            try FileManager.default.createDirectory(at: store, withIntermediateDirectories: true)
        } catch {
            throw .storeUnavailable
        }
    }

    /// The paths of this device: the one place that asks the system for a folder.
    static func onDevice() -> AppPaths {
        AppPaths(
            root: URL.applicationSupportDirectory.appendingPathComponent("PrestoCVNext", isDirectory: true),
            temporary: FileManager.default.temporaryDirectory
        )
    }

    /// The store of the released app, which the launch imports from. It lies in the app's own container, so an app with
    /// another container, such as PrestoCVNext, finds none there and imports nothing.
    static func legacyStoreOnDevice() -> URL {
        URL.applicationSupportDirectory.appendingPathComponent("PrestoCV", isDirectory: true)
            .appendingPathComponent("CVs", isDirectory: true)
    }

    /// What the released app left in its Application Support that holds nothing the person wrote, which the launch removes
    /// once the import has gone through: derived from the same folder as the legacy store.
    static func legacyLeftoversOnDevice() -> LegacyLeftoverPaths {
        LegacyLeftoverPaths(applicationSupport: URL.applicationSupportDirectory)
    }

    /// The folders where the system puts the copy of a file opened in the app: `<bundle id>-Inbox` in the temporary folder
    /// (iOS 26 and later), and `Inbox` in Documents (older systems). The import deletes a copy only when it lies directly in
    /// one of them. With no bundle id there is no temporary inbox to name, so only the one in Documents is given.
    static func importCopies(temporary: URL, documents: URL, bundleID: String?) -> [URL] {
        let older = documents.appendingPathComponent("Inbox", isDirectory: true)
        guard let bundleID, !bundleID.isEmpty else { return [older] }
        return [temporary.appendingPathComponent("\(bundleID)-Inbox", isDirectory: true), older]
    }

    /// The copy folders of this device. On macOS a file opened in the app is opened where it is, with no copy, so there is
    /// no copy folder: a person's own `~/Documents/Inbox` is never emptied.
    static func importCopiesOnDevice() -> [URL] {
        #if os(iOS)
        importCopies(
            temporary: FileManager.default.temporaryDirectory, documents: URL.documentsDirectory,
            bundleID: Bundle.main.bundleIdentifier
        )
        #else
        []
        #endif
    }
}
