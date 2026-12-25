import Testing
import PrestoCVDomain
import PrestoCVWorkflowPorts
@testable import PrestoCVPresentation

/// From a value of an import's review to its field in the editor (#700): the page it is on opens, and the view is asked
/// for the field once.
@MainActor
@Suite("From the review to the field")
struct ReviewSpotTests {

    func editor(narrow: Bool) async throws -> EditorViewModel {
        let world = ShellReviewTests.World()
        let editor = try await world.importDraft()
        editor.layoutChanged(isNarrow: narrow)
        return editor
    }

    // MARK: Where each value leads

    @Test("the name, the title and the place are on the page of the details", arguments: [
        (ReviewedField.name, EditorField.fullName), (.title, .professionalTitle), (.location, .location),
    ])
    func detailsOpenTheirPage(reviewed: ReviewedField, field: EditorField) async throws {
        let editor = try await editor(narrow: true)

        editor.showReviewed(reviewed)

        #expect(editor.isDetailsOpen)
        #expect(editor.spotToShow?.place == .details(field))
    }

    @Test("the summary is in the form, so the page that was open closes")
    func summaryIsInTheForm() async throws {
        let editor = try await editor(narrow: true)
        editor.openDetails()

        editor.showReviewed(.summary)

        #expect(!editor.isDetailsOpen)
        #expect(editor.spotToShow?.place == .form(.summary))
    }

    nonisolated static let rows: [(ReviewedField, EditorSection, EditorField)] = [
        (.experience(1), .experiences, .experienceRole), (.experiencePeriod(1), .experiences, .experiencePeriod),
        (.education(1), .education, .educationDegree), (.educationPeriod(1), .education, .educationPeriod),
        (.educationLocation(1), .education, .educationSchool), (.language(1), .languages, .language),
        (.certification(1), .certifications, .certificationName),
        (.certificationYear(1), .certifications, .certificationIssued),
    ]

    /// An editor open on a draft with one row in each section the review can name, as an import leaves it.
    func editorWithRows(narrow: Bool) async throws -> (EditorViewModel, [EditorSection: [RowID]]) {
        let editor = Editing().editor(.draft(CVDraft(cv: try EditorContentMappingTests().fullCV())))
        await editor.load()
        editor.layoutChanged(isNarrow: narrow)
        let ids = Dictionary(uniqueKeysWithValues: EditorSection.allCases.map { ($0, editor.content.rowIDs(in: $0)) })
        return (editor, ids)
    }

    @Test("a value of a row opens the row's page on a narrow screen, and stays in the form on a wide one",
          arguments: rows, [true, false])
    func rowsLeadToTheirField(row: (ReviewedField, EditorSection, EditorField), narrow: Bool) async throws {
        let (editor, ids) = try await editorWithRows(narrow: narrow)
        let id = try #require(ids[row.1]?.first, "the draft has a row in \(row.1)")

        editor.showReviewed(row.0)

        #expect(editor.spotToShow?.place == .row(row.1, id, row.2))
        #expect(editor.openedEntry == (narrow ? EditorEntry(section: row.1, row: id) : nil))
    }

    @Test("a language the import did not keep leads to the languages, with no row")
    func languageNotKeptLeadsToItsSection() async throws {
        let editor = try await editor(narrow: true)

        editor.showReviewed(.languageNotKept(1))

        #expect(editor.spotToShow?.place == .section(.languages))
        #expect(editor.openedEntry == nil)
    }

    // MARK: The person changed the rows meanwhile

    @Test("a row counts by its place when the draft opened, whatever was added over it")
    func rowsCountAsTheDraftOpened() async throws {
        let (editor, ids) = try await editorWithRows(narrow: true)
        let id = try #require(ids[.experiences]?.first)
        editor.addRow(to: .experiences)

        editor.showReviewed(.experience(1))

        #expect(editor.openedEntry == EditorEntry(section: .experiences, row: id))
    }

    @Test("a row the person removed, or one the draft never had, leads to its section")
    func missingRowLeadsToItsSection() async throws {
        let (editor, ids) = try await editorWithRows(narrow: true)
        let id = try #require(ids[.experiences]?.first)
        editor.removeRow(in: .experiences, id: id)
        editor.confirmRemoval()

        editor.showReviewed(.experience(1))
        #expect(editor.spotToShow?.place == .section(.experiences))
        #expect(editor.openedEntry == nil)

        editor.showReviewed(.education(40))
        #expect(editor.spotToShow?.place == .section(.education))
    }

    // MARK: Once

    @Test("a shown place is asked for no more, and an older report takes nothing from a newer request")
    func eachRequestIsReportedOnce() async throws {
        let editor = try await editor(narrow: false)
        editor.showReviewed(.summary)
        let first = try #require(editor.spotToShow)
        editor.showReviewed(.summary)
        let second = try #require(editor.spotToShow)

        editor.spotWasShown(first)
        #expect(editor.spotToShow == second)

        editor.spotWasShown(second)
        #expect(editor.spotToShow == nil)
    }

    @Test("closing the page the value is on drops the request")
    func closingThePageDropsTheRequest() async throws {
        let (editor, _) = try await editorWithRows(narrow: true)

        editor.showReviewed(.name)
        editor.closeDetails()
        #expect(editor.spotToShow == nil)

        editor.showReviewed(.experience(1))
        editor.closeEntry()
        #expect(editor.spotToShow == nil)
    }

    // MARK: Through the sheet

    @Test("a value chosen in the sheet shows its field once the sheet is gone, and only once")
    func choosingClosesTheSheetFirst() async throws {
        let world = ShellReviewTests.World()
        let editor = try await world.importDraft()
        let review = try #require(world.shell.review)
        review.openSheet()

        review.choose(try #require(review.entries.last))
        #expect(!review.isSheetShown)
        #expect(editor.spotToShow == nil, "the sheet is still on its way out")

        world.shell.reviewSheetWent()
        let spot = try #require(editor.spotToShow)
        #expect(spot.place == .details(.fullName))

        editor.spotWasShown(spot)
        world.shell.reviewSheetWent()
        #expect(editor.spotToShow == nil)
    }

    @Test("a sheet closed with no choice shows no field")
    func closingShowsNothing() async throws {
        let world = ShellReviewTests.World()
        let editor = try await world.importDraft()
        let review = try #require(world.shell.review)
        review.openSheet()

        review.closeSheet()
        world.shell.reviewSheetWent()

        #expect(editor.spotToShow == nil)
        #expect(!editor.isDetailsOpen)
    }
}
