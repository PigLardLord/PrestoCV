import PDFKit
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// The pages of a PDF, one under the other on the light grey of a raised ground (`plainCardGround`), fitted to the width
/// and zoomed in up to four times.
///
/// Setting the scale limits turns PDFKit's own fit (`autoScales`) off, so the view keeps the fit by hand: at each layout the
/// smallest scale is the fit and the largest four times it, and a view that stood at the old fit moves to the new one,
/// while a zoom the person chose stays.
final class PDFPagesView: PDFView {
    /// How far the person zooms in, as a multiple of the fit.
    static let zoomLimit: CGFloat = 4
    private static let tolerance: CGFloat = 0.001

    /// The fit of the last layout with a document, nil before it.
    private var fittedScale: CGFloat?

    /// The PDF to show once the update under way is done, with whom to tell once it is laid out; nil when none waits.
    private var waiting: (pdf: Data, whenShown: (@MainActor () -> Void)?)?

    /// Whom to tell once the shown document stands at the fit, nil when nobody waits for it.
    private var whenFitted: (@MainActor () -> Void)?

    /// The step that shows the waiting PDF once the update is done, nil when none is due.
    private(set) var showing: Task<Void, Never>?

    /// Whether assistive technologies skip the pages, because the screen tells what they hold in another way.
    var isForTheEyeOnly = false {
        didSet { applyHiding() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    /// Shows a document at the fit, from its first page, and tells `whenShown` once it stands there; a document that
    /// could not be read is never said to be shown.
    ///
    /// A method, not an override of `document`: PDFKit reads `document` on its own queues (the page analyzer that looks
    /// for form fields as pages come into view), and an override is main-actor code, which traps when read there.
    func show(_ shown: PDFDocument?, whenShown: (@MainActor () -> Void)?) {
        document = shown
        fittedScale = nil
        whenFitted = shown == nil ? nil : whenShown
        askForLayout()
    }

    /// Shows a PDF once the update under way is done; of several given meanwhile, the last. `whenShown` is told once
    /// that PDF's pages are laid out at the fit; a PDF that another takes the place of is never said to be shown.
    /// PDFKit draws the laid-out pages a moment later, on its own queues, and says nothing when it has.
    ///
    /// A new document takes PDFKit's old pages out of the window, and one of them may hold the focus. Given up inside
    /// SwiftUI's update, the focus makes SwiftUI read its graph again in the middle of that update, and the update never
    /// ends: the app stops answering (#407). After the update, it is an ordinary change of focus. PDFKit reads the whole
    /// file when it opens it, so it opens off the main actor (R19); a PDF given while one opens takes its place. The
    /// shown document is laid out at once, in the same step, so `whenShown` is told there too, outside SwiftUI's update;
    /// only a view with no room yet tells it later, from the first layout that fits the pages.
    func showAfterTheUpdate(_ pdf: Data, whenShown: (@MainActor () -> Void)?) {
        waiting = (pdf, whenShown)
        guard showing == nil else { return }
        showing = Task { @MainActor [weak self] in
            while let next = self?.takeWaiting() {
                let opened = await Self.open(next.pdf)
                guard let self else { return }
                if self.waiting == nil {
                    self.show(opened, whenShown: next.whenShown)
                    self.layOutNow()
                }
            }
            self?.showing = nil
        }
    }

    private func takeWaiting() -> (pdf: Data, whenShown: (@MainActor () -> Void)?)? {
        defer { waiting = nil }
        return waiting
    }

    /// The document of a PDF, read off the main actor.
    @concurrent private nonisolated static func open(_ pdf: Data) async -> sending PDFDocument? {
        PDFDocument(data: pdf)
    }

    /// Keeps the fit and the zoom limits after a layout.
    private func fit() {
        guard document != nil else { return }
        let fit = scaleFactorForSizeToFit
        guard fit > 0 else { return }
        let wereAtTheFit = fittedScale.map { abs(scaleFactor - $0) < Self.tolerance } ?? true
        limitZoom(toFit: fit)
        if wereAtTheFit, abs(scaleFactor - fit) >= Self.tolerance { scaleFactor = fit }
        fittedScale = fit
        if let fitted = whenFitted {
            whenFitted = nil
            fitted()
        }
    }

    /// Sets the limits to the fit and to four times it. PDFKit refuses a smallest scale above the largest one, so the limit
    /// that moves away from the other is set first.
    private func limitZoom(toFit fit: CGFloat) {
        let largest = fit * Self.zoomLimit
        guard abs(minScaleFactor - fit) >= Self.tolerance || abs(maxScaleFactor - largest) >= Self.tolerance else { return }
        if fit > maxScaleFactor {
            maxScaleFactor = largest
            minScaleFactor = fit
        } else {
            minScaleFactor = fit
            maxScaleFactor = largest
        }
    }

    private func configure() {
        autoScales = true
        displayMode = .singlePageContinuous
        displayDirection = .vertical
        displaysPageBreaks = true
        paintThePagesLight()
        applyHiding()
    }

    // MARK: - Platform

    #if os(iOS)
    override func layoutSubviews() {
        super.layoutSubviews()
        fit()
    }

    private func askForLayout() { setNeedsLayout() }

    private func layOutNow() { layoutIfNeeded() }

    /// A page stays white in dark mode, as it prints, and so does the grey around it.
    private func paintThePagesLight() {
        overrideUserInterfaceStyle = .light
        backgroundColor = .init(Color.plainCardGround)
    }

    private func applyHiding() { accessibilityElementsHidden = isForTheEyeOnly }
    #else
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        fit()
    }

    private func askForLayout() { needsLayout = true }

    private func layOutNow() { layoutSubtreeIfNeeded() }

    /// A page stays white in dark mode, as it prints, and so does the grey around it.
    private func paintThePagesLight() {
        appearance = NSAppearance(named: .aqua)
        backgroundColor = .init(Color.plainCardGround)
    }

    /// AppKit has no flag that hides a view's children (`accessibilityHidden` is the app's attribute): the view gives
    /// none while it is for the eye only.
    private func applyHiding() { NSAccessibility.post(element: self, notification: .layoutChanged) }

    override func accessibilityChildren() -> [Any]? {
        isForTheEyeOnly ? [] : super.accessibilityChildren()
    }

    override func isAccessibilityElement() -> Bool {
        isForTheEyeOnly ? false : super.isAccessibilityElement()
    }
    #endif
}

/// A PDF's pages in SwiftUI (`PDFPagesView`). The document is read again only when `id` changes, so that a redraw keeps
/// the person's zoom and scroll; each one, the first too, is opened off the main actor and shown once SwiftUI's update
/// is done (`showAfterTheUpdate`), and `shown` is then told its id: until then the view shows no page, or the pages of
/// the document before. PDFKit draws the pages a moment after `shown` is told, and says nothing when it has.
#if os(iOS)
struct PDFPages<ID: Hashable>: UIViewRepresentable {
    let pdf: Data
    let id: ID
    let isForTheEyeOnly: Bool
    /// Told the id of each PDF once its pages are laid out at the fit, once for each; nil when nobody waits for it.
    let shown: (@MainActor (ID) -> Void)?

    func makeCoordinator() -> ShownDocument<ID> { ShownDocument() }

    func makeUIView(context: Context) -> PDFPagesView { make(context.coordinator) }

    func updateUIView(_ view: PDFPagesView, context: Context) { update(view, context.coordinator) }
}
#else
struct PDFPages<ID: Hashable>: NSViewRepresentable {
    let pdf: Data
    let id: ID
    let isForTheEyeOnly: Bool
    /// Told the id of each PDF once its pages are laid out at the fit, once for each; nil when nobody waits for it.
    let shown: (@MainActor (ID) -> Void)?

    func makeCoordinator() -> ShownDocument<ID> { ShownDocument() }

    func makeNSView(context: Context) -> PDFPagesView { make(context.coordinator) }

    func updateNSView(_ view: PDFPagesView, context: Context) { update(view, context.coordinator) }
}
#endif

extension PDFPages {
    /// The first document opens as the later ones do, off the main actor (R19); the view shows no page meanwhile.
    private func make(_ document: ShownDocument<ID>) -> PDFPagesView {
        let view = PDFPagesView(frame: .zero)
        view.isForTheEyeOnly = isForTheEyeOnly
        document.id = id
        view.showAfterTheUpdate(pdf, whenShown: whenShown)
        return view
    }

    /// The flag is set on each update: SwiftUI's `accessibilityHidden` does not reach into a hosted view.
    private func update(_ view: PDFPagesView, _ document: ShownDocument<ID>) {
        view.isForTheEyeOnly = isForTheEyeOnly
        guard document.id != id else { return }
        document.id = id
        view.showAfterTheUpdate(pdf, whenShown: whenShown)
    }

    /// Tells `shown` the id of this PDF, not of the one on screen when the step runs.
    private var whenShown: (@MainActor () -> Void)? {
        guard let shown else { return nil }
        let id = id
        return { shown(id) }
    }
}

/// The identity of the document a `PDFPages` view shows.
@MainActor
final class ShownDocument<ID: Hashable> {
    var id: ID?
}
