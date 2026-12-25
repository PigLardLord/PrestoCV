/// A page that stands over the editor's form: the personal details, or a row's.
public enum EditorPage: Hashable, Sendable {
    case details
    case entry(EditorEntry)
}

extension EditorViewModel {
    /// The pages over the form, as the screen's stack shows them: one at most.
    public var pages: [EditorPage] {
        if let openedEntry { return [.entry(openedEntry)] }
        return isDetailsOpen ? [.details] : []
    }

    /// The system changed the stack's pages. It only ever takes the page away, as Back does: a page opens from the form.
    public func pagesChanged(to pages: [EditorPage]) {
        guard pages.isEmpty else { return }
        if openedEntry != nil { closeEntry() }
        if isDetailsOpen { closeDetails() }
    }
}
