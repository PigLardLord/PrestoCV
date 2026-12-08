#if DEBUG
import Foundation
import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// What a stand-in of the device's camera hands over when a UI test saves a scan (`-PrestoCVNextScanPages`), as the
/// simulator has no camera that scans (#167). Only a Debug build has the type (`ReleaseHygieneTests`).
public struct ScanFixture: Sendable {
    /// The pages the stand-in's Save hands to the import, as the camera hands over the pages a person saved
    public let pages: any ScannedPages
}

/// A scan of the corpus as the camera would hand it over: the PDF of its pages, read off the main actor when the import
/// asks for it, counted as the fixture says.
struct CorpusScan: ScannedPages {
    let file: URL
    let count: Int

    @concurrent func pdf() async throws -> Data {
        try Data(contentsOf: file)
    }
}

/// The device's document camera for the UI tests: it scans, and the person answers about the camera as the fixture says.
struct GivenScanning: DocumentScanning {
    let allows: Bool

    var canScan: Bool { true }

    func cameraAllowed() async -> Bool { allows }
}
#endif
