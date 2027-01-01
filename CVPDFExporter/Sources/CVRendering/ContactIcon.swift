/// The small drawings that stand before the contacts of a header in two groups (#1052): fixed shapes of the builder's
/// own, in the colour of the text around them. They hold no text and are hidden from assistive readers, so the contact's
/// own text says all.
enum ContactIcon: String, CaseIterable, Sendable {
    case email, phone, location, website

    private var shape: String {
        switch self {
        case .email: #"<path d="M3 6h18v12H3z"/><path d="M3 7l9 7 9-7"/>"#
        case .phone:
            #"<path d="M6 3h4l2 5-2.500 1.500a11 11 0 0 0 5 5L16 12l5 2v4a3 3 0 0 1-3 3A15 15 0 0 1 3 6a3 3 0 0 1 3-3z"/>"#
        case .location: #"<path d="M12 21s7-6.500 7-12a7 7 0 0 0-14 0c0 5.500 7 12 7 12z"/><circle cx="12" cy="9" r="2.500"/>"#
        case .website:
            #"<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3 3.500 6 3.500 9S15 18 12 21c-3-3-3.500-6-3.500-9S9 6 12 3z"/>"#
        }
    }

    var svg: String {
        #"<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" "#
            + #"stroke-linejoin="round" aria-hidden="true">"# + shape + "</svg>"
    }
}
