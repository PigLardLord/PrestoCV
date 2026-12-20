import PrestoCVPresentation

extension NoticeTone {
    /// The tone the design system gives a notice of this kind: the colour of its tile and the word VoiceOver reads for
    /// it. A problem is red; a warning, something that works and lacks a part, is the caution's orange.
    var look: Tone {
        switch self {
        case .problem: .problem
        case .warning: .caution
        }
    }
}
