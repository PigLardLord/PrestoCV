import Foundation

/// One CV of the list, as app values. The CV itself stays in the list's view model.
public struct CVRow: Hashable, Sendable, Identifiable {
    public let reference: CVReference
    /// The text the row shows as its title, in the view's words: no other row of the list shows the same (the domain's
    /// `CVTitle.labels`).
    public let label: String
    /// The title the person gave, empty when none: the rename starts from it, never from the label.
    public let title: String
    /// The line under the title, by the domain's rule (`CVSubtitle`); empty when it has none.
    public let subtitle: String
    /// When the store saved the CV last. The view words the time since, from the list's `now`.
    public let lastSaved: Date?
    /// The tag of the language the document is written in, nil when automatic.
    public let language: String?
    /// The look the CV is printed in, for the picture of its page; nil while the options cannot tell its colours.
    public let look: CVRowLook?

    public var id: CVReference { reference }
}

/// The look of a CV as the list draws its page (#694): the design and the palette it is printed in, the code of the
/// design's name, which the view words (R13), the sketch of the design's page, and the palette's two colours. It is the
/// CV's own look, or the one its design or the default design gives a CV that keeps none.
public struct CVRowLook: Hashable, Sendable {
    public let design: String
    /// The code of the design's name, nil when the options do not offer the design.
    public let designName: String?
    public let palette: String
    public let sketch: CVPageSketch
    /// The colour of the headings and the rules.
    public let primary: LookChoice.RGB
    /// The colour of the page.
    public let background: LookChoice.RGB
}

/// How a design lays out the top of its page, drawn small in the list: one case for each bundled design, and a plain
/// page for any other.
public enum CVPageSketch: Hashable, Sendable {
    /// The name at the leading side in the primary colour, a grey line under it, then a rule.
    case professional
    /// A band of the primary colour across the top, with the name in it.
    case modern
    /// The name centred, a thin grey rule under it.
    case minimal
    /// The name and the lines set close, two columns of lines under it.
    case compact
    /// A page with lines of text and no heading of its own.
    case plain

    /// The sketch of the design with this id.
    public init(design: String) {
        switch design {
        case "professional": self = .professional
        case "modern": self = .modern
        case "minimal": self = .minimal
        case "compact": self = .compact
        default: self = .plain
        }
    }
}
