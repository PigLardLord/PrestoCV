internal import PrestoCVDomain
import PrestoCVWorkflowPorts

/// Where the person's text stands with the store, as a code the view words (R13).
public enum SaveStatus: Hashable, Sendable {
    /// The store holds what the form shows, and nothing waits: "saved on this device".
    case saved
    /// A change waits for the pause, or for the editor to be left.
    case pending
    /// The store is being written or read.
    case saving
    /// The CV has nothing to keep yet; nothing is stored until it has.
    case notEnoughContent
    /// A text is above its limit; nothing is stored until it is shorter.
    case textTooLong(EditorField)
    /// A section has more entries than its limit.
    case tooManyEntries(EditorSection)
    /// The CV as a whole is too large to store.
    case tooLarge
    /// A field holds text that cannot be read as its kind (an e-mail address, a phone number, a web address). The rest
    /// is stored; that field is not.
    case unreadable(EditorField)
    /// Someone saved the CV elsewhere since it was opened: `reload()` or `saveAsCopy()`.
    case conflict
    /// The CV was deleted elsewhere: `saveAsCopy()` keeps the text.
    case deletedElsewhere
    /// The store could not be written. The next change or `saveNow()` tries again.
    case failed
}

/// Where the last export stands. Separate from `SaveStatus`: each is reset only by its own intent.
public enum ExportStatus: Hashable, Sendable {
    case idle
    case exporting
    case done(pages: Int)
    /// The document needs more pages than it got.
    case truncated(pages: Int, required: Int)
    /// The CV lacks what an export needs.
    case notReady
    /// The document language has no bundled headings; nothing is exported in another language.
    case unsupportedLanguage
    case invalid
    /// The PDF lacks `missing` of the document's texts.
    case incomplete(missing: Int)
    /// `lines` text lines of the PDF are outside their page or too small to read.
    case textNotVisible(lines: Int)
    /// No design can print the PDF: the default design did not pass its check (#566). "Try again" checks the designs again.
    case designsUnavailable
    case failed
}

/// A PDF made again in full after a pick in the export sheet, a look or a language, for VoiceOver to tell with its
/// pages: each one is a new value, so that two in a row with the same pages are both told.
public struct RemadePDF: Hashable, Sendable {
    public let pages: Int
    /// Which PDF made again of the sheet this is, counted from one.
    let ordinal: Int
}

/// An export of the sheet that waits for the check of its design (#566), for VoiceOver to tell that the PDF is being
/// prepared: each one is a new value.
public struct DesignWait: Hashable, Sendable {
    /// Which wait of the sheet this is, counted from one.
    let ordinal: Int
}

/// What the export sheet tells VoiceOver of the designs while they are checked (#566): designs joined the picker, the
/// check ended and the picker offers all the designs that passed, or both. Each one is a new value.
public struct DesignsAnnouncement: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Designs joined the picker while the check runs.
        case joined
        /// The check ended.
        case checked
        /// Designs joined in the change that ended the check, and no join of that check was told: both in one
        /// announcement, since a second one would cut the first short.
        case joinedAndChecked
    }

    public let kind: Kind
    /// Which announcement of the designs this is, counted from one.
    let ordinal: Int
}

/// A field of the editor's form, named by a status so that the view can mark it.
public enum EditorField: Hashable, Sendable, CaseIterable {
    case title, fullName, professionalTitle, email, phone, location, website, summary
    case experienceRole, experienceCompany, experienceLocation, experienceDescription, experiencePeriod
    case educationDegree, educationSchool, educationDescription, educationPeriod
    case skillName, skillLevel, language, languageProficiency
    case certificationName, certificationIssuer, certificationDescription, certificationIssued, certificationLink
    case profilePlatform, profileLink, interest
}

/// A section of the editor's form.
public enum EditorSection: Hashable, Sendable, CaseIterable {
    case experiences, education, skills, languages, certifications, profiles, interests
}

// MARK: - From the domain's codes

extension SaveStatus {
    /// Whether the status says that another save or a deletion changed the CV in the store.
    var saysTheCVChangedElsewhere: Bool {
        switch self {
        case .conflict, .deletedElsewhere: true
        case .saved, .pending, .saving, .notEnoughContent, .textTooLong, .tooManyEntries, .tooLarge, .unreadable, .failed:
            false
        }
    }

    /// Every failure of the store has its status (R7).
    init(_ failure: EditFailure) {
        switch failure {
        case .conflict: self = .conflict
        case .deletedElsewhere: self = .deletedElsewhere
        case .tooLarge, .cvTooLarge: self = .tooLarge
        case .notEnoughContent: self = .notEnoughContent
        case .textTooLong(let field): self = .textTooLong(EditorField(field))
        case .tooManyEntries(let section): self = .tooManyEntries(EditorSection(section))
        // A draft the store could not read back is no fault of the person's text: the coach's integration (story A6
        // of #507) gives it words of its own
        case .unavailable, .draftNotValid: self = .failed
        }
    }

    /// The status of content waiting to be written, by the domain's verdict on it: content that may be stored waits for its
    /// write, anything else says why it is not stored.
    init(waiting verdict: SaveVerdict) {
        switch verdict {
        case .ok: self = .pending
        case .notEnoughContent: self = .notEnoughContent
        case .textTooLong(let field): self = .textTooLong(EditorField(field))
        case .tooManyEntries(let section): self = .tooManyEntries(EditorSection(section))
        case .cvTooLarge: self = .tooLarge
        case .draftNotValid: self = .failed
        }
    }
}

extension ExportStatus {
    init(_ failure: ExportFailure) {
        switch failure {
        case .notReady: self = .notReady
        case .unsupportedLanguage: self = .unsupportedLanguage
        case .invalidDocument: self = .invalid
        case .incomplete(let missing): self = .incomplete(missing: missing)
        case .textNotVisible(let lines): self = .textNotVisible(lines: lines)
        case .designsUnavailable: self = .designsUnavailable
        case .renderingFailed: self = .failed
        }
    }

    /// The status offers "Try again": no design can print the PDF, and the designs can be checked again (#566).
    public var offersRetry: Bool { self == .designsUnavailable }
}

extension EditorField {
    init(_ field: CVTextField) {
        switch field {
        case .title: self = .title
        case .fullName: self = .fullName
        case .professionalTitle: self = .professionalTitle
        case .location: self = .location
        case .summary: self = .summary
        case .experienceRole: self = .experienceRole
        case .experienceCompany: self = .experienceCompany
        case .experienceLocation: self = .experienceLocation
        case .experienceDescription: self = .experienceDescription
        case .educationDegree: self = .educationDegree
        case .educationSchool: self = .educationSchool
        case .educationDescription: self = .educationDescription
        case .skillName: self = .skillName
        case .language: self = .language
        case .certificationName: self = .certificationName
        case .certificationIssuer: self = .certificationIssuer
        case .certificationDescription: self = .certificationDescription
        case .profilePlatform: self = .profilePlatform
        case .interest: self = .interest
        }
    }
}

extension EditorSection {
    init(_ section: CVSection) {
        switch section {
        case .experiences: self = .experiences
        case .education: self = .education
        case .skills: self = .skills
        case .languages: self = .languages
        case .certifications: self = .certifications
        case .profiles: self = .profiles
        case .interests: self = .interests
        }
    }
}
