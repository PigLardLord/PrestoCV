/// A page that stands over the editor's form: the personal details, a row's, or the ready lines of the person's trade.
public enum EditorPage: Hashable, Sendable {
    case details
    case entry(EditorEntry)
    case readyLines
}

extension EditorViewModel {
    /// The pages over the form, as the screen's stack shows them: one at most.
    public var pages: [EditorPage] {
        if let openedEntry { return [.entry(openedEntry)] }
        if isDetailsOpen { return [.details] }
        return isReadyLinesOpen ? [.readyLines] : []
    }

    /// The system changed the stack's pages. It only ever takes the page away, as Back does: a page opens from the form.
    public func pagesChanged(to pages: [EditorPage]) {
        guard pages.isEmpty else { return }
        if openedEntry != nil { closeEntry() }
        if isDetailsOpen { closeDetails() }
        closeReadyLines()
    }

    /// Opens the page of the ready lines (#720) in place of any other: from the card, the menu or the export's notice.
    func openReadyLines() {
        if openedEntry != nil { closeEntry() }
        if isDetailsOpen { closeDetails() }
        isReadyLinesOpen = true
    }

    /// The person went back to the form.
    func closeReadyLines() { isReadyLinesOpen = false }
}
