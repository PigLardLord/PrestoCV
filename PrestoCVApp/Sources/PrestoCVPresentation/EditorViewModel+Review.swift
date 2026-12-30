/// The place in the editor a value of an import's review leads to: the field to correct, with its row where the field
/// is a row's, or a section alone when the value has no row, such as a language the import did not keep.
public struct ReviewSpot: Hashable, Sendable {
    public enum Place: Hashable, Sendable {
        /// The summary, in the form
        case form(EditorField)
        /// A field of the page of the personal details
        case details(EditorField)
        /// A field of a row, in the form or on the row's page
        case row(EditorSection, RowID, EditorField)
        /// A section whose row is not there
        case section(EditorSection)
    }

    public let place: Place
    /// Counts the values the person chose, so that the same place chosen again is a new request.
    let request: Int

    /// Whether the spot is this field: of the row, or, with no row, of the details or the summary.
    public func leads(to field: EditorField, row: RowID?) -> Bool {
        switch place {
        case .form(let asked), .details(let asked): row == nil && asked == field
        case .row(_, let id, let asked): id == row && asked == field
        case .section: false
        }
    }
}

extension ReviewedField {
    /// The section and the position, counted from one, of the row the value is in, with the field to correct; nil for a
    /// value of the personal details, of the summary, or of a language the draft does not hold.
    var rowPlace: (section: EditorSection, position: Int, field: EditorField)? {
        switch self {
        case .name, .title, .location, .summary, .languageNotKept: nil
        case .experience(let position): (.experiences, position, .experienceRole)
        case .experiencePeriod(let position): (.experiences, position, .experiencePeriod)
        case .education(let position): (.education, position, .educationDegree)
        case .educationPeriod(let position): (.education, position, .educationPeriod)
        // The form has no field for the place of a study: it goes with the school
        case .educationLocation(let position): (.education, position, .educationSchool)
        case .language(let position): (.languages, position, .language)
        case .certification(let position): (.certifications, position, .certificationName)
        case .certificationYear(let position): (.certifications, position, .certificationIssued)
        }
    }
}

extension EditorViewModel {

    /// Leads the person to the field of a value they chose in the import's review: opens the page the field is on, or
    /// closes the one that stands over it, and asks the view for the field (`spotToShow`). A row is the one that stood
    /// at that position when the draft opened, wherever the person moved it; when they removed it, its section shows.
    public func showReviewed(_ reviewed: ReviewedField) {
        guard opening == .open else { return }
        isReordering = false
        pendingRemoval = nil
        spotsAsked += 1
        let place = place(of: reviewed)
        closeReadyLines()
        closeCorrections()
        closeProposedProfile()
        switch place {
        case .details:
            openedEntry = nil
            openDetails()
        case .row(let section, let id, _):
            closeDetails()
            openedEntry = showsOnAPage(section) ? EditorEntry(section: section, row: id) : nil
        case .form, .section:
            closeDetails()
            openedEntry = nil
        }
        spotToShow = ReviewSpot(place: place, request: spotsAsked)
    }

    /// The view put the focus in the field of `spot`, or brought its section into view. A report about an older request
    /// takes nothing from the one made since.
    public func spotWasShown(_ spot: ReviewSpot) {
        if spotToShow == spot { spotToShow = nil }
    }

    private func place(of reviewed: ReviewedField) -> ReviewSpot.Place {
        if let (section, position, field) = reviewed.rowPlace {
            guard let id = openingRows[section]?.dropFirst(position - 1).first,
                  form.holdsOnce(EditorEntry(section: section, row: id)) else { return .section(section) }
            return .row(section, id, field)
        }
        return switch reviewed {
        case .title: .details(.professionalTitle)
        case .location: .details(.location)
        case .summary: .form(.summary)
        case .languageNotKept: .section(.languages)
        case .name: .details(.fullName)
        // Every other value is a row's, answered above
        case .experience, .experiencePeriod: .section(.experiences)
        case .education, .educationPeriod, .educationLocation: .section(.education)
        case .language: .section(.languages)
        case .certification, .certificationYear: .section(.certifications)
        }
    }
}
