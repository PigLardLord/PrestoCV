/// A section of the editor's form (#696), in the order the form shows them: the summary, a field of its own, then the
/// sections of rows in the order the form has always shown them, interests last. It is the code the view gives a
/// symbol, the colour of a tile and words (R13).
public enum EditorFormSection: Hashable, Sendable, CaseIterable {
    case summary
    case experiences, education, skills, languages, certifications, profiles, interests

    /// The form section of a section of rows.
    public init(_ section: EditorSection) {
        self = switch section {
        case .experiences: .experiences
        case .education: .education
        case .skills: .skills
        case .languages: .languages
        case .certifications: .certifications
        case .profiles: .profiles
        case .interests: .interests
        }
    }

    /// The section of rows it shows; nil for the summary.
    public var rows: EditorSection? {
        switch self {
        case .summary: nil
        case .experiences: .experiences
        case .education: .education
        case .skills: .skills
        case .languages: .languages
        case .certifications: .certifications
        case .profiles: .profiles
        case .interests: .interests
        }
    }

    /// The code of the colour of its header's tile (R13), as the owner's design review chose them (2026-12-09,
    /// decision 3), with the job and the study on the azure and the orange the folder already has.
    public var hue: SectionHue {
        switch self {
        case .summary: .iris
        case .experiences: .azure
        case .education: .orange
        case .skills: .violet
        case .languages: .green
        case .certifications: .mint
        case .profiles: .cyan
        case .interests: .pink
        }
    }
}

/// The colour of the tile of a section's header, as a code the view gives a colour (R13): one for each section, so
/// that the sections tell apart at a glance, as the tiles of the system's Settings do.
public enum SectionHue: Hashable, Sendable, CaseIterable {
    case iris, azure, orange, violet, green, mint, pink, cyan
}

extension EditorViewModel {

    /// The sections of the form, in the order it shows them.
    public var formSections: [EditorFormSection] {
        EditorFormSection.allCases
    }

    /// The number the header of `section` shows: its rows; nil when it has none, so that an empty section shows no
    /// count, and for the summary, which is a field.
    public func count(of section: EditorFormSection) -> Int? {
        guard let rows = section.rows else { return nil }
        let count = form.rowIDs(in: rows).count
        return count > 0 ? count : nil
    }
}
