import PrestoCVWorkflowPorts

/// The pages a person scanned, which a view hands to the import screen and the screen hands on unread. The port owns the
/// type; the camera of the app's platform layer names it through here, as a view may import no port (R5).
public typealias ScannedPages = PrestoCVWorkflowPorts.ScannedPages

/// The device's document camera, as far as the import screen needs to know it (#167): whether there is one, and whether
/// the person lets the app use it. The app's platform layer implements it (VisionKit and AVFoundation on iOS; a Mac has no
/// document camera), and the composition root hands it to the screen, as it hands `BackgroundTime` (R3, R17).
public protocol DocumentScanning: Sendable {
    /// True on a device whose camera scans documents: false on a Mac and on the simulator.
    @MainActor var canScan: Bool { get }
    /// Whether the person lets the app use the camera. The first time, the system asks them; a camera they did not allow,
    /// or one the device restricts, is false.
    @MainActor func cameraAllowed() async -> Bool
}
