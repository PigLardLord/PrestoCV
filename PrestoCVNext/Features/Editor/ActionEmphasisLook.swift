import PrestoCVPresentation

extension ActionEmphasis {
    /// The look the design system gives a way on of this emphasis: the way to take filled, a way that drops what the
    /// person made red, any other bordered.
    var look: ButtonEmphasis {
        switch self {
        case .preferred: .preferred
        case .standard: .standard
        case .destructive: .destructive
        }
    }
}
