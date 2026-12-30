internal import PrestoCVDomain
import PrestoCVWorkflowPorts

// From the import port's values to the screen's (#396), one to one: each switch names every case (R7).

extension ImportedDraft {
    /// The CV goes into the draft as it is, to be stored without a touch (#278); the review keeps the import's order
    /// and the person's words, and whether the CV was read from a scan, whatever its source: a PDF chosen in Files may
    /// be one.
    init(_ outcome: ImportOutcome, from source: ImportSource) {
        let saving: SaveStatus? = switch outcome.saving {
        case .ok: nil
        case .notEnoughContent, .textTooLong, .tooManyEntries, .cvTooLarge, .draftNotValid:
            SaveStatus(waiting: outcome.saving)
        }
        self.init(start: .draft(CVDraft(cv: outcome.cv, isStoredUntouched: true)),
                  review: ImportReview(entries: outcome.review.map(ReviewEntry.init), notImported: outcome.notImported,
                                       source: source, isScanned: outcome.isScanned),
                  saving: saving)
    }
}

extension ImportProblem {
    /// The problem the screen tells for a failure. A camera scan has words of its own where a PDF's would be wrong: what
    /// to scan again rather than which PDF to choose, and never that the camera stopped, which only the camera tells.
    init(_ failure: ImportFailure, from source: ImportSource) {
        let scan = source == .scan
        if source == .linkedIn {
            self = Self.archiveProblem(failure)
            return
        }
        switch failure {
        case .empty: self = scan ? .scanEmpty : .empty
        case .noText: self = scan ? .scanEmpty : .noText
        case .tooLarge: self = scan ? .scanTooLarge : .tooLarge
        case .tooManyPages: self = scan ? .scanTooManyPages : .tooManyPages
        case .encrypted: self = .encrypted
        case .unreadable: self = scan ? .scanUnreadable : .unreadable
        case .fileNotRead: self = .fileNotRead
        case .notLinkedIn: self = .notLinkedIn
        }
    }

    /// What LinkedIn's archive says for each failure: a ZIP with no LinkedIn file, or one that holds no text, is not
    /// LinkedIn's; a locked or damaged one cannot be read; a larger one is too large. It has no page or text to speak of.
    private static func archiveProblem(_ failure: ImportFailure) -> ImportProblem {
        switch failure {
        case .empty, .noText, .notLinkedIn: .notLinkedIn
        // An archive has no pages: `tooManyPages` cannot come from it, and is kept for the switch to name every case
        case .tooLarge, .tooManyPages: .archiveTooLarge
        case .encrypted, .unreadable: .archiveUnreadable
        case .fileNotRead: .fileNotRead
        }
    }
}

extension ReviewEntry {
    init(_ item: ImportReviewItem) {
        self.init(field: ReviewedField(item.field), reason: ReviewReason(item.reason), text: item.text)
    }
}

extension ReviewedField {
    init(_ field: ImportReviewField) {
        switch field {
        case .name: self = .name
        case .title: self = .title
        case .location: self = .location
        case .summary: self = .summary
        case .experience(let entry): self = .experience(entry)
        case .experiencePeriod(let entry): self = .experiencePeriod(entry)
        case .education(let entry): self = .education(entry)
        case .educationPeriod(let entry): self = .educationPeriod(entry)
        case .educationLocation(let entry): self = .educationLocation(entry)
        case .language(let entry): self = .language(entry)
        case .languageNotKept(let entry): self = .languageNotKept(entry)
        case .certificationYear(let entry): self = .certificationYear(entry)
        case .certification(let entry): self = .certification(entry)
        }
    }
}

extension ReviewReason {
    init(_ reason: ImportReviewReason) {
        switch reason {
        case .nameByPosition: self = .nameByPosition
        case .titleByPosition: self = .titleByPosition
        case .locationByPosition: self = .locationByPosition
        case .summaryWithoutHeading: self = .summaryWithoutHeading
        case .roleOrEmployerByOrder: self = .roleOrEmployerByOrder
        case .entryBoundsUnsure: self = .entryBoundsUnsure
        case .headingUnsure: self = .headingUnsure
        case .periodUnreadable: self = .periodUnreadable
        case .periodOpenEnd: self = .periodOpenEnd
        case .periodNotARange: self = .periodNotARange
        case .levelNotCEFR: self = .levelNotCEFR
        case .levelsDiffer: self = .levelsDiffer
        case .levelMissing: self = .levelMissing
        case .locationNotKept: self = .locationNotKept
        case .yearUnreadable: self = .yearUnreadable
        case .descriptionOrEntryUnsure: self = .descriptionOrEntryUnsure
        case .issuerUnsure: self = .issuerUnsure
        case .experienceWithoutHeading: self = .experienceWithoutHeading
        }
    }
}
