import PrestoCVPresentation
import SwiftUI
#if os(iOS)
import AVFoundation
import UIKit
import VisionKit
#endif

/// The device's document camera (#167): VisionKit's camera on an iPhone or iPad that has one, and AVFoundation's answer
/// about the camera. A Mac and the simulator have no such camera, so the import screen offers no scan there.
struct SystemDocumentScanning: DocumentScanning {
    @MainActor var canScan: Bool {
        #if os(iOS)
        // VisionKit names the devices whose camera scans; the simulator has no camera at all
        VNDocumentCameraViewController.isSupported && AVCaptureDevice.default(for: .video) != nil
        #else
        false
        #endif
    }

    @MainActor func cameraAccess() async -> CameraAccess {
        #if os(iOS)
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .allowed
        case .notDetermined:
            // The system asks the person, with the camera's purpose string
            return await AVCaptureDevice.requestAccess(for: .video) ? .allowed : .denied
        case .restricted:
            // Screen Time or a profile turns the camera off: the app's page in Settings cannot turn it on
            return .restricted
        default:
            return .denied
        }
        #else
        return .denied
        #endif
    }
}

extension URL {
    /// The app's page in the system's Settings, where the person can allow the camera; none on a Mac.
    static var appSettings: URL? {
        #if os(iOS)
        URL(string: UIApplication.openSettingsURLString)
        #else
        nil
        #endif
    }
}

extension View {
    /// Shows the device's document camera over the whole screen while `isPresented` is true. The camera closes when the
    /// person saves the pages, cancels, or it stops; only once it is gone is the screen told of the pages saved
    /// (`onSave`) or of the camera that stopped (`onFailure`), so that what follows, the reading layer or an alert, shows
    /// over the screen and not over a camera that is closing. A cancel tells nothing but the closing, which sets
    /// `isPresented` to false. A Mac shows nothing.
    ///
    /// A Debug build launched with scan pages for the UI tests shows a stand-in instead (`cameraStandIn`): the
    /// simulator has no camera.
    func documentCamera(
        isPresented: Binding<Bool>, onSave: @escaping (any ScannedPages) -> Void, onFailure: @escaping () -> Void
    ) -> some View {
        modifier(DocumentCameraPresentation(isPresented: isPresented, onSave: onSave, onFailure: onFailure))
    }
}

/// How the camera, or its stand-in, ended.
private enum CameraEnd {
    case scanned(any ScannedPages)
    case failed
    case cancelled
}

private struct DocumentCameraPresentation: ViewModifier {
    @Binding var isPresented: Bool
    let onSave: (any ScannedPages) -> Void
    let onFailure: () -> Void
    /// How the camera ended, kept until it has closed
    @State private var ended: CameraEnd?
    #if DEBUG
    @Environment(\.cameraStandIn) private var standIn
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        content.fullScreenCover(isPresented: $isPresented, onDismiss: tell) { camera }
        #else
        // A Mac has no document camera, and its import offers no scan (`canScan`)
        content
        #endif
    }

    @ViewBuilder
    private var camera: some View {
        #if DEBUG
        if let standIn {
            CameraStandIn(pages: standIn, end: close)
        } else {
            systemCamera
        }
        #else
        systemCamera
        #endif
    }

    @ViewBuilder
    private var systemCamera: some View {
        #if os(iOS)
        DocumentCamera(end: close)
            .ignoresSafeArea()
        #endif
    }

    /// The camera ended: it closes, and how it ended waits for the closing to be over
    private func close(_ end: CameraEnd) {
        ended = end
        isPresented = false
    }

    private func tell() {
        let end = ended
        ended = nil
        switch end {
        case .scanned(let pages): onSave(pages)
        case .failed: onFailure()
        case .cancelled, nil: break
        }
    }
}

// MARK: - iOS

#if os(iOS)
/// VisionKit's document camera, which hands each of its three ends to `end`, and nothing else.
private struct DocumentCamera: UIViewControllerRepresentable {
    let end: (CameraEnd) -> Void

    func makeCoordinator() -> CameraDelegate { CameraDelegate(end: end) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ camera: VNDocumentCameraViewController, context: Context) {
        context.coordinator.end = end
    }
}

/// The camera's delegate. VisionKit calls it on the main thread, where the camera lives, so the conformance is the main
/// actor's; the delegate dismisses nothing itself, as the cover closes the camera.
@MainActor
private final class CameraDelegate: NSObject, @MainActor VNDocumentCameraViewControllerDelegate {
    var end: (CameraEnd) -> Void

    init(end: @escaping (CameraEnd) -> Void) {
        self.end = end
    }

    func documentCameraViewController(
        _ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan
    ) {
        end(.scanned(CameraScan(pictures: SavedScan(scan), count: scan.pageCount)))
    }

    func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
        end(.cancelled)
    }

    func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: any Error) {
        end(.failed)
    }
}

/// The pages a person saved in the camera, which the import counts before it asks for any (R8). `pdf()` then makes one
/// PDF of them off the main actor (R19), a page at a time: each picture at most 2200 pixels on its longer side, as a
/// JPEG, on a page as wide as an A4 page, 595 points, and of a size a PDF holds.
struct CameraScan: ScannedPages {
    let pictures: any ScanPictures
    let count: Int

    /// Sharp enough for the text of a CV, small enough for ten pages to stay well under the import's 20 MB
    static let longerSide: CGFloat = 2200
    private static let quality: CGFloat = 0.8
    static let pageWidth: CGFloat = 595
    /// The tallest page a PDF holds, in points
    static let longestPage: CGFloat = 14_400
    /// The shortest side of a page a PDF holds, in points
    static let shortestPage: CGFloat = 3

    @concurrent func pdf() async throws -> Data {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else { throw ScanNotEncoded() }
        for index in 0..<count {
            try Task.checkCancellation()
            let page = try Self.page(of: await pictures.picture(at: index))
            var box = Self.box(width: page.width, height: page.height)
            context.beginPage(mediaBox: &box)
            context.draw(page, in: box)
            context.endPage()
        }
        context.closePDF()
        return data as Data
    }

    /// A page as wide as an A4 page, in the picture's proportions. A picture so long and thin that its page would be
    /// taller than a PDF holds has a page as tall as that, and narrower; one so wide and flat that its page would be
    /// shorter than a PDF holds has a page as short as that, and wider. The picture is at most 2200 pixels long and at
    /// least one wide, so the other side stays within the PDF's sizes too.
    private static func box(width: Int, height: Int) -> CGRect {
        let wide = CGFloat(width) / CGFloat(height)
        let tall = pageWidth / wide
        if tall > longestPage {
            return CGRect(x: 0, y: 0, width: longestPage * wide, height: longestPage)
        }
        if tall < shortestPage {
            return CGRect(x: 0, y: 0, width: shortestPage * wide, height: shortestPage)
        }
        return CGRect(x: 0, y: 0, width: pageWidth, height: tall)
    }

    /// The picture, upright and scaled down, as a JPEG the PDF keeps as it is; a side is at least a pixel, however thin
    /// the picture.
    private static func page(of picture: UIImage) throws -> CGImage {
        let pixels = CGSize(width: picture.size.width * picture.scale, height: picture.size.height * picture.scale)
        guard pixels.width >= 1, pixels.height >= 1 else { throw ScanNotEncoded() }
        let factor = min(1, longerSide / max(pixels.width, pixels.height))
        let size = CGSize(width: max(1, (pixels.width * factor).rounded()),
                          height: max(1, (pixels.height * factor).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        // Eight bits a channel, as the JPEG keeps: a wide-colour device would draw in twice the memory for nothing
        format.preferredRange = .standard
        let jpeg = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: quality) { _ in
            picture.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let provider = CGDataProvider(data: jpeg as CFData),
              let page = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true,
                                 intent: .defaultIntent) else { throw ScanNotEncoded() }
        return page
    }
}

/// Where the pictures of a scan are: VisionKit's scan, or a test's pictures. The PDF takes them one at a time, on the
/// main actor, where VisionKit made them.
protocol ScanPictures: Sendable {
    @MainActor func picture(at index: Int) -> UIImage
}

/// The scan VisionKit handed over, kept on the main actor.
@MainActor
private final class SavedScan: ScanPictures {
    private let scan: VNDocumentCameraScan

    init(_ scan: VNDocumentCameraScan) {
        self.scan = scan
    }

    func picture(at index: Int) -> UIImage {
        scan.imageOfPage(at: index)
    }
}

/// A picture of the scan that could not be made a page of the PDF; the import says the scan was not saved.
struct ScanNotEncoded: Error {}
#endif

// MARK: - The stand-in of the UI tests

#if DEBUG
extension EnvironmentValues {
    /// The pages a stand-in of the camera hands over, in place of the device's camera: set at the root of a Debug build
    /// that was launched with the UI tests' argument for them.
    @Entry var cameraStandIn: (any ScannedPages)?
}

/// What the UI tests see in place of the device's camera, which the simulator lacks: the ways the camera ends. Its texts
/// are for the tests, in no catalog.
private struct CameraStandIn: View {
    let pages: any ScannedPages
    let end: (CameraEnd) -> Void

    var body: some View {
        List {
            Button { end(.scanned(pages)) } label: { Text(verbatim: "Save") }
                .accessibilityIdentifier("scan.standIn.save")
            Button { end(.failed) } label: { Text(verbatim: "Fail") }
                .accessibilityIdentifier("scan.standIn.fail")
            Button(role: .cancel) { end(.cancelled) } label: { Text(verbatim: "Cancel") }
                .accessibilityIdentifier("scan.standIn.cancel")
        }
    }
}
#endif
