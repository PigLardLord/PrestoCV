import Testing
@testable import PrestoCVPresentation

/// The review beside the editor: shown while it has something to check, and always after a scan (#682), until the
/// person dismisses it or the editor stored the CV (ADR 0027).
@MainActor
@Suite("Import review")
struct ImportReviewViewModelTests {

    private let entries = [
        ReviewEntry(field: .experiencePeriod(2), reason: .periodOpenEnd, text: "03/2019 –"),
        ReviewEntry(field: .name, reason: .nameByPosition, text: "Ada Ferro"),
    ]

    private func review(_ entries: [ReviewEntry], notImported: String, scanned: Bool = false) -> ImportReviewViewModel {
        ImportReviewViewModel(review: ImportReview(entries: entries, notImported: notImported, source: .file,
                                                   isScanned: scanned))
    }

    @Test("it shows the entries in their order and the text not imported whole")
    func showsEntriesAndNotImported() {
        let model = review(entries, notImported: "Hobbies:\n  chess, sailing\n")

        #expect(model.entries == entries)
        #expect(model.notImported == "Hobbies:\n  chess, sailing\n")
        #expect(model.hasEntries && model.hasNotImported)
        #expect(model.isShown)
    }

    @Test("once the editor stored the CV the review ends")
    func editorStoredEndsTheReview() {
        let model = review(entries, notImported: "Hobbies: chess")

        model.editorStored()

        #expect(model.isShown == false)
        #expect(model.entries == entries)
    }

    @Test("a person who goes from the review to a value finds the others there after the correction is stored")
    func correctingFromTheReviewKeepsIt() {
        let model = review(entries, notImported: "Hobbies: chess")
        model.openSheet()
        model.choose(entries[0])

        model.editorStored()

        #expect(model.isShown)
        model.openSheet()
        #expect(model.isSheetShown, "the review opens again for the next value")
        model.closeSheet()
        model.dismiss()
        #expect(model.isShown == false)
    }

    @Test("once the person dismissed it the review ends")
    func dismissEndsTheReview() {
        let model = review(entries, notImported: "Hobbies: chess")

        model.dismiss()

        #expect(model.isShown == false)
        #expect(model.notImported == "Hobbies: chess")
    }

    @Test("entries alone or a text not imported alone are shown, until one of the two calls")
    func shownUntilEitherCall() {
        let onlyEntries = review(entries, notImported: "")
        let onlyText = review([], notImported: "Hobbies: chess")

        #expect(onlyEntries.isShown && !onlyEntries.hasNotImported)
        #expect(onlyText.isShown && !onlyText.hasEntries)
        #expect(onlyEntries.isShown && onlyText.isShown)
    }

    @Test("the review of a text, or of a PDF's text, with nothing to check is never shown")
    func emptyReviewIsNotShown() {
        let model = review([], notImported: "")

        #expect(model.isShown == false)
        #expect(!model.hasEntries && !model.hasNotImported)
        #expect(!model.offersSheet)
    }

    @Test("a second store, or a dismiss after it, changes nothing")
    func storedTwiceIsHarmless() {
        let model = review(entries, notImported: "Hobbies: chess")

        model.editorStored()
        model.editorStored()
        model.dismiss()

        #expect(model.isShown == false)
        #expect(model.entries == entries && model.notImported == "Hobbies: chess")
    }

    @Test("the notice's words follow what the review holds: values to check, a text to copy, or both")
    func noticeKindFollowsWhatTheReviewHolds() {
        #expect(review(entries, notImported: "Hobbies: chess").noticeKind == .checkAndCopy)
        #expect(review(entries, notImported: "").noticeKind == .checkOnly)
        #expect(review([], notImported: "Hobbies: chess").noticeKind == .copyOnly)
        #expect(review([], notImported: "").noticeKind == nil)
        let dismissed = review(entries, notImported: "Hobbies: chess")
        dismissed.dismiss()
        #expect(dismissed.noticeKind == nil)
    }

    @Test("the sheet opens only while the review is shown, and closes")
    func sheetOpensOnlyWhileShown() {
        let model = review(entries, notImported: "Hobbies: chess")
        let empty = review([], notImported: "")
        let dismissed = review(entries, notImported: "Hobbies: chess")
        dismissed.dismiss()

        #expect(model.offersSheet)
        model.openSheet()
        empty.openSheet()
        dismissed.openSheet()

        #expect(model.isSheetShown)
        #expect(!empty.isSheetShown)
        #expect(!dismissed.isSheetShown)
        model.closeSheet()
        #expect(!model.isSheetShown)
    }

    @Test("a sheet open when the review ends stays until the person closes it")
    func sheetOutlivesTheNotice() {
        let model = review(entries, notImported: "Hobbies: chess")
        model.openSheet()

        model.editorStored()

        #expect(!model.isShown)
        #expect(model.isSheetShown)
        model.closeSheet()
        #expect(!model.isSheetShown)
    }

    @Test("each copy of the text not imported is counted, so that each is told, and the next sheet starts with none")
    func copyCountsEachTap() {
        let model = review(entries, notImported: "Hobbies: chess")
        model.openSheet()
        #expect(model.copyCount == 0 && !model.didCopy)

        model.noteCopied()
        #expect(model.copyCount == 1 && model.didCopy)
        model.noteCopied()
        #expect(model.copyCount == 2 && model.didCopy)
        model.closeSheet()
        #expect(model.copyCount == 2, "the sheet on its way out tells nothing more")
        model.openSheet()
        #expect(model.copyCount == 0 && !model.didCopy)
    }

    // MARK: A scan

    /// A scan's words may be misread or missing whatever the rules flagged (#677), so its review is always shown, also
    /// when a scan gives nothing to check and nothing to copy (#682).
    @Test("a scan's review with nothing to check or copy is shown, says to check every field, and offers no sheet")
    func scanWithNothingListedIsShownWithoutASheet() {
        let model = review([], notImported: "", scanned: true)

        #expect(model.isShown)
        #expect(model.noticeKind == .scanCheckOnly)
        #expect(!model.offersSheet, "the sheet would be empty")
        model.openSheet()
        #expect(!model.isSheetShown)
    }

    @Test("a scan's notice says to check every field, and to copy the text that fits no field when there is one")
    func scanNoticeKindFollowsTheTextToCopy() {
        #expect(review(entries, notImported: "Hobbies: chess", scanned: true).noticeKind == .scanCheckAndCopy)
        #expect(review([], notImported: "Hobbies: chess", scanned: true).noticeKind == .scanCheckAndCopy)
        #expect(review(entries, notImported: "", scanned: true).noticeKind == .scanCheckOnly)
    }

    @Test("a scan with values to check or a text to copy offers the sheet, which opens")
    func scanWithSomethingListedOffersTheSheet() {
        for model in [review(entries, notImported: "", scanned: true),
                      review([], notImported: "Hobbies: chess", scanned: true)] {
            #expect(model.offersSheet)
            model.openSheet()
            #expect(model.isSheetShown)
        }
    }

    // MARK: LinkedIn's archive

    /// A draft from LinkedIn's archive is the person's LinkedIn data, not a CV they wrote, so its notice says so (#166).
    @Test("the notice of LinkedIn's archive names LinkedIn's data, and follows what the review holds as any notice does")
    func linkedInNoticeNamesTheData() {
        func linkedIn(_ entries: [ReviewEntry], notImported: String) -> ImportReviewViewModel {
            ImportReviewViewModel(review: ImportReview(entries: entries, notImported: notImported, source: .linkedIn,
                                                       isScanned: false))
        }
        #expect(linkedIn(entries, notImported: "EX-0001").noticeKind == .linkedInCheckAndCopy)
        #expect(linkedIn(entries, notImported: "").noticeKind == .linkedInCheckOnly)
        #expect(linkedIn([], notImported: "EX-0001").noticeKind == .linkedInCopyOnly)
        let nothing = linkedIn([], notImported: "")
        #expect(!nothing.isShown && nothing.noticeKind == nil, "an archive with nothing to check or copy shows no notice")
        for source: ImportSource in [.pasted, .file] {
            let other = ImportReviewViewModel(review: ImportReview(entries: entries, notImported: "x", source: source,
                                                                   isScanned: false))
            #expect(other.noticeKind == .checkAndCopy, "\(source)")
        }
    }

    @Test("a scan's review ends as any review does: on Dismiss, or once the editor stored a change")
    func scanReviewEnds() {
        let dismissed = review([], notImported: "", scanned: true)
        let stored = review([], notImported: "", scanned: true)

        dismissed.dismiss()
        stored.editorStored()

        #expect(!dismissed.isShown && dismissed.noticeKind == nil)
        #expect(!stored.isShown && stored.noticeKind == nil)
    }
}
