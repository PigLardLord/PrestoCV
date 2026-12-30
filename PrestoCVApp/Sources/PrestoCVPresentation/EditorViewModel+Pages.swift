/// A page that stands over the editor's form: the personal details, a row's, the ready lines of the person's trade,
/// the corrections of their own texts, or the profile proposed from their answers.
public enum EditorPage: Hashable, Sendable {
    case details
    case entry(EditorEntry)
    case readyLines
    /// The question on a qualification, asked again over the page of the ready lines
    case qualification
    case corrections
    case proposedProfile

    /// Whether the page keeps Export in its bar on a wide screen.
    public var hasExport: Bool { [.readyLines, .corrections, .proposedProfile].contains(self) }
}

extension EditorViewModel {
    /// The pages over the form, as the screen's stack shows them: one at most, and over the ready lines their question.
    public var pages: [EditorPage] {
        if let openedEntry { return [.entry(openedEntry)] }
        if isDetailsOpen { return [.details] }
        if isReadyLinesOpen { return reopenedQualification == nil ? [.readyLines] : [.readyLines, .qualification] }
        if isProposedProfileOpen { return [.proposedProfile] }
        return isCorrectionsOpen ? [.corrections] : []
    }

    /// The system changed the stack's pages. It only ever takes pages away, as Back does: the app opens them.
    public func pagesChanged(to pages: [EditorPage]) {
        if pages == [.readyLines] { reopenedQualification = nil }
        guard pages.isEmpty else { return }
        if openedEntry != nil { closeEntry() }
        if isDetailsOpen { closeDetails() }
        closeReadyLines()
        closeCorrections()
        closeProposedProfile()
    }

    /// Opens the page of the ready lines (#720) in place of any other: from the card, the menu or the export's notice.
    func openReadyLines() {
        if openedEntry != nil { closeEntry() }
        if isDetailsOpen { closeDetails() }
        closeCorrections()
        closeProposedProfile()
        isReadyLinesOpen = true
    }

    /// Opens the page of the corrections (#993) in place of any other, from the same places.
    func openCorrections() {
        if openedEntry != nil { closeEntry() }
        if isDetailsOpen { closeDetails() }
        closeReadyLines()
        closeProposedProfile()
        isCorrectionsOpen = true
    }

    /// Opens the page of the proposed profile (#993) in place of any other, from its row in the form.
    func openProposedProfile() {
        if openedEntry != nil { closeEntry() }
        if isDetailsOpen { closeDetails() }
        closeReadyLines()
        closeCorrections()
        isProposedProfileOpen = true
    }

    /// The person went back to the form.
    func closeReadyLines() {
        isReadyLinesOpen = false
        reopenedQualification = nil
    }

    /// The person went back to the form.
    func closeCorrections() { isCorrectionsOpen = false }

    /// The person went back to the form.
    func closeProposedProfile() { isProposedProfileOpen = false }
}
