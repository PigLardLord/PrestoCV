#if DEBUG
import Foundation

/// A ZIP of the bundle that a stand-in of the picker of LinkedIn's archive hands over in place of the system's picker
/// of files, so that a UI test chooses an archive with no file of its own on the simulator (`-PrestoCVNextArchive`).
/// Only a Debug build has the type (`ReleaseHygieneTests`). The file is the bundle's own, in no folder of copies, so
/// letting it go leaves it in place.
public struct ArchiveFixture: Sendable {
    /// The ZIP the stand-in's Choose hands to the import, as the picker hands over the file a person chose
    public let file: URL
}
#endif
