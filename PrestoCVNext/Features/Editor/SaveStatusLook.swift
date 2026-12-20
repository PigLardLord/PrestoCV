import PrestoCVPresentation

extension SaveProgress {
    /// The mark the design system draws for it under the CV's name: turning arrows while a save runs, a tick once the
    /// store holds the text.
    var mark: SaveStatusTitle.Mark {
        switch self {
        case .saving: .saving
        case .saved: .saved
        }
    }
}
