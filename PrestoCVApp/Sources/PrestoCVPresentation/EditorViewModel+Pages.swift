/// A page that stands over the editor's form: the personal details, a row's, the ready lines of the person's trade, or
/// the corrections of their own texts.
public enum EditorPage: Hashable, Sendable {
    case details
    case entry(EditorEntry)
    case readyLines
    case corrections

    /// Whether the page keeps Export in its bar on a wide screen.
    public var hasExport: Bool { self == .readyLines || self == .corrections }
}

extension EditorViewModel {
    /// The pages over the form, as the screen's stack shows them: one at most.
    public var pages: [EditorPage] {
        if let openedEntry { return [.entry(openedEntry)] }
        if isDetailsOpen { return [.details] }
        if isReadyLinesOpen { return [.readyLines] }
        return isCorrectionsOpen ? [.corrections] : []
    }

    /// The system changed the stack's pages. It only ever takes the page away, as Back does: a page opens from the form.
    public func pagesChanged(to pages: [EditorPage]) {
        guard pages.isEmpty else { return }
        if openedEntry != nil { closeEntry() }
        if isDetailsOpen { closeDetails() }
        closeReadyLines()
        closeCorrections()
    }

    /// Opens the page of the ready lines (#720) in place of any other: from the card, the menu or the export's notice.
    func openReadyLines() {
        if openedEntry != nil { closeEntry() }
        if isDetailsOpen { closeDetails() }
        closeCorrections()
        isReadyLinesOpen = true
    }

    /// Opens the page of the corrections (#993) in place of any other, from the same places.
    func openCorrections() {
        if openedEntry != nil { closeEntry() }
        if isDetailsOpen { closeDetails() }
        closeReadyLines()
        isCorrectionsOpen = true
    }

    /// The person went back to the form.
    func closeReadyLines() { isReadyLinesOpen = false }

    /// The person went back to the form.
    func closeCorrections() { isCorrectionsOpen = false }
}
