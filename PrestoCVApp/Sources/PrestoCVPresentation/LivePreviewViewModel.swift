import Observation

/// The page beside the editor on a wide screen (#703): the PDF of the CV as the form shows it, made again a short pause
/// after the person stops typing, saved or not. It is an export sheet that stays open, so the look, the language, what
/// the CV lacks and the share are the sheet's: a look chosen under the page is the look of the CV.
@MainActor
@Observable
public final class LivePreviewViewModel {

    /// The export whose PDF the page shows.
    public let sheet: ExportSheetViewModel

    /// A tap on Export that sent nothing, for VoiceOver to tell: each one is a new value. Nil before the first.
    public private(set) var unsent: UnsentPDF?

    /// Fixes the end of a pause now, and gives the wait for it.
    @ObservationIgnored private let pauseFromNow: () -> () async throws -> Void
    /// Waits for the person to stop typing; nil when the page follows all that was typed.
    @ObservationIgnored private var typing: Task<Void, Never>?
    /// True from a tap on Export until the PDF it sends is made.
    @ObservationIgnored private var sends = false

    /// Whether a tap on Export still waits for its PDF.
    var waitsToSend: Bool { sends }

    /// Whether the person has something of the page open over the screen: the share, from the writing of its file, the
    /// PDF on the whole screen or the designs.
    var hasSomethingOpen: Bool {
        sheet.writing || sheet.openShare != nil || sheet.fullPDF != nil || sheet.showsAllDesigns
    }

    /// - Parameters:
    ///   - sheet: The export of the open CV, which reads the form at the start of each PDF.
    ///   - clock: The clock the pause is measured on.
    ///   - pause: How long after the last change the PDF is made again, so that a burst of typing makes one.
    public init(sheet: ExportSheetViewModel, clock: any Clock<Duration>, pause: Duration) {
        self.sheet = sheet
        self.pauseFromNow = Self.pause(pause, on: clock)
    }

    private static func pause<C: Clock<Duration>>(_ pause: Duration, on clock: C) -> () -> () async throws -> Void {
        {
            let deadline = clock.now.advanced(by: pause)
            return { try await clock.sleep(until: deadline, tolerance: nil) }
        }
    }

    // MARK: Intents

    /// Makes the first PDF. The shell calls it as it shows the page.
    func start() {
        sheet.staysOpen = true
        sheet.start()
    }

    /// The form changed: the PDF is made again once the person paused, or at once when a tap on Export waits for it, so
    /// that what is sent is never behind the form.
    public func contentChanged() {
        guard !sends else { return follow() }
        typing?.cancel()
        let waitForThePause = pauseFromNow()
        typing = Task { [weak self] in
            do {
                try await waitForThePause()
            } catch {
                // Only a newer change, a tap on Export or the end of the page cancels the pause
                return
            }
            self?.follow()
        }
    }

    /// Export: opens the way to send or save the PDF of the CV as the form shows it now. A change the page does not
    /// show yet is made first, without the pause; a CV that makes no PDF sends nothing, and the lines under the page
    /// say why.
    public func send() {
        if typing != nil { follow() }
        sends = true
        sendWhenMade()
    }

    /// Closes what the page opened over the screen, the share, the PDF on the whole screen and the designs, and sends
    /// nothing for a tap that still waits. The page stays, and its PDF is made again.
    func closeSheets() {
        sends = false
        sheet.closeAllDesigns()
        follow()
    }

    /// A sheet takes the screen: a tap on Export that waits for its PDF, or for the file of its share, opens nothing
    /// over it.
    func takeBackExport() {
        sends = false
        sheet.callOffShare()
    }

    /// The page goes away: nothing is made or sent any more.
    func stop() {
        typing?.cancel()
        typing = nil
        sends = false
        sheet.stop()
    }

    // MARK: Following

    private func follow() {
        typing?.cancel()
        typing = nil
        sheet.refresh()
    }

    /// Sends the PDF once it is made; until then it looks again at each change of the export.
    private func sendWhenMade() {
        guard sends else { return }
        switch sheet.shareAvailability {
        case .ready:
            sends = false
            sheet.share()
        case .unavailable:
            sends = false
            unsent = UnsentPDF(ordinal: (unsent?.ordinal ?? 0) + 1)
        case .preparing:
            withObservationTracking {
                _ = sheet.shareAvailability
            } onChange: { [weak self] in
                Task { @MainActor in self?.sendWhenMade() }
            }
        }
    }
}

/// A tap on Export that sent nothing: the CV makes no PDF, and the lines under the page say why.
public struct UnsentPDF: Hashable, Sendable {
    /// Counts the taps, so that each one is a new value.
    let ordinal: Int
}
