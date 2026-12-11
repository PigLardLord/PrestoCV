import PrestoCVWorkflowPorts

/// The pages a person scanned, which a view hands to the import screen and the screen hands on unread. The port owns the
/// type; the camera of the app's platform layer names it through here, as a view may import no port (R5).
public typealias ScannedPages = PrestoCVWorkflowPorts.ScannedPages

/// The device's document camera, as far as the import screen needs to know it (#167): whether there is one, and whether
/// the app may use it. The app's platform layer implements it (VisionKit and AVFoundation on iOS; a Mac has no
/// document camera), and the composition root hands it to the screen, as it hands `BackgroundTime` (R3, R17).
public protocol DocumentScanning: Sendable {
    /// True on a device whose camera scans documents: false on a Mac and on the simulator.
    @MainActor var canScan: Bool { get }
    /// Whether the app may use the camera. The first time, the system asks the person.
    @MainActor func cameraAccess() async -> CameraAccess
}

/// Whether the app may use the camera, and if not, who decided it.
public enum CameraAccess: Sendable {
    case allowed
    /// The person did not allow it: the app's page in Settings can allow it.
    case denied
    /// The device turns the camera off for the app (Screen Time, or a profile of an organisation): the app's page in
    /// Settings cannot allow it.
    case restricted
}
