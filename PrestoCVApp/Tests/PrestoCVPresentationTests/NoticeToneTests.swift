import Foundation
import Testing
import PrestoCVDomain
@testable import PrestoCVPresentation

/// Each notice names its tone (#702): the view draws it as the colour of the notice's tile and VoiceOver reads it
/// first. Something that went wrong is a problem; something that worked and left a part out, or out of date, is a
/// warning; a fact the person should know, with nothing wrong, is information. The tone keeps what the notice means
/// today.
@Suite("Tones of the notices")
struct NoticeToneTests {
    private static let reference = CVReference(id: CVID(UUID(uuidString: "00000000-0000-0000-0000-000000000702")!))

    @Test("A change saved while the list could not be read again is a warning; a list, files or a row that failed are problems",
          arguments: [
        (ListNotice.stale, NoticeTone.warning),
        (.failed, .problem),
        (.unreadable(StoreNotice(kinds: [.corrupt, .tooLarge])), .problem),
        (.rowFailure(RowFailure(reference: reference, label: "Backend", status: .conflict, number: 1)), .problem),
        (.rowFailure(RowFailure(reference: reference, label: "Backend", status: .failed, number: 2)), .problem),
    ])
    func listNoticeTone(_ notice: ListNotice, _ expected: NoticeTone) {
        #expect(notice.tone == expected)
    }

    @Test("A status that holds the person in the editor raises a problem; a status with no notice names no tone",
          arguments: [
        (SaveStatus.conflict, NoticeTone?.some(.problem)),
        (.deletedElsewhere, .problem),
        (.failed, .problem),
        (.tooLarge, .problem),
        (.textTooLong(.summary), .problem),
        (.tooManyEntries(.skills), .problem),
        (.saved, nil),
        (.pending, nil),
        (.saving, nil),
        (.notEnoughContent, nil),
        (.unreadable(.email), nil),
    ])
    func editorNoticeTone(_ status: SaveStatus, _ expected: NoticeTone?) {
        #expect(status.noticeTone == expected)
    }

    @Test("The notice of a kept editor is a problem, whatever kept its text: the text is not stored")
    func keptNoticeTone() {
        for status in everySaveStatus() {
            let notice = KeptNotice(id: 1, label: "Backend", status: status, canRetry: false)
            #expect(notice.tone == .problem, "\(status)")
        }
    }

    @Test("Old CVs left out by the import are a warning; an import that did not run is a problem", arguments: [
        (LegacyImportNotice.notImported(2), NoticeTone.warning),
        (.didNotRun, .problem),
    ])
    func legacyNoticeTone(_ notice: LegacyImportNotice, _ expected: NoticeTone) {
        #expect(notice.tone == expected)
    }

    @Test("Licences that could not be read are a problem; a list loading or loaded shows no notice", arguments: [
        (LicencesState.failed, NoticeTone?.some(.problem)),
        (.loading, nil),
        (.loaded, nil),
    ])
    func licencesNoticeTone(_ state: LicencesState, _ expected: NoticeTone?) {
        #expect(state.noticeTone == expected)
    }

    @Test("The notice of the diagnostics informs, over the runs and over none; the screen that loads shows none",
          arguments: [
        (DiagnosticsState.empty, NoticeTone?.some(.information)),
        (.listed, .information),
        (.loading, nil),
    ])
    func diagnosticsNoticeTone(_ state: DiagnosticsState, _ expected: NoticeTone?) {
        #expect(state.noticeTone == expected)
    }

    @Test("An export no design can print is a problem; no other status of the export raises a notice", arguments: [
        (ExportStatus.designsUnavailable, NoticeTone?.some(.problem)),
        (.idle, nil),
        (.exporting, nil),
        (.done(pages: 2), nil),
        (.truncated(pages: 1, required: 2), nil),
        (.notReady, nil),
        (.unsupportedLanguage, nil),
        (.invalid, nil),
        (.incomplete(missing: 1), nil),
        (.textNotVisible(lines: 1), nil),
        (.failed, nil),
    ])
    func exportNoticeTone(_ status: ExportStatus, _ expected: NoticeTone?) {
        #expect(status.noticeTone == expected)
    }

    @Test("A mail handed to Mail informs; a mail that could not be prepared and a share that failed are problems",
          arguments: [
        (SupportNotice.Kind.mailSent, NoticeTone.information),
        (.mailFailed, .problem),
        (.shareFailed, .problem),
    ])
    func supportNoticeTone(_ kind: SupportNotice.Kind, _ expected: NoticeTone) {
        #expect(SupportNotice(kind: kind, ordinal: 1).tone == expected)
    }

    @Test("A tip that waits for approval informs, one that did not go through is a problem, and the rest has no tone",
          arguments: [
        (TipAttempt.pending, NoticeTone?.some(.information)),
        (.failed, .problem),
        (.unreachable, .problem),
        (.idle, nil),
        (.buying(.small), nil),
        (.thanked, nil),
    ])
    func tipAttemptNoticeTone(_ attempt: TipAttempt, _ expected: NoticeTone?) {
        #expect(attempt.noticeTone == expected)
    }

    @Test("Tips switched off on the device are a fact to know; tips that could not be read are a problem", arguments: [
        (TipUnavailability.notAllowed, NoticeTone.information),
        (.unreachable, .problem),
        (.noOffers, .problem),
        (.failed, .problem),
    ])
    func tipUnavailabilityTone(_ reason: TipUnavailability, _ expected: NoticeTone) {
        #expect(reason.tone == expected)
    }
}
