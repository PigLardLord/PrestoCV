import PrestoCVPresentation
import SwiftUI

/// The summary, in a section of its own under the card (#696), with the header of its tile and no count: a field, empty
/// until the person writes in it, with no row that adds one. Under it, while a profile composed from their answers is
/// proposed or was decided on, the row that opens its page (#993).
struct SummarySection: View {
    @Bindable var editor: EditorViewModel
    let proposedProfile: ProfileProposalViewModel?
    let focus: FieldFocus<EditorField>

    var body: some View {
        Section {
            ParagraphField("editor.field.summary", text: $editor.content.summary, focus: focus, as: .summary)
                .fieldInput(EditorField.summary.input)
                .accessibilityIdentifier("editor.field.summary")
                .takesReviewed(.summary) { focus.take(.summary) }
                .id(EditorField.summary)
            if let proposedProfile, let line = proposedProfile.rowLine {
                PageRow(
                    title: String(localized: "proposedProfile.title"), line: String(localized: line.words), level: nil
                ) {
                    proposedProfile.open()
                }
                .accessibilityIdentifier("editor.proposedProfile")
            }
        } header: {
            EditorFormSection.summary.header(count: editor.count(of: .summary))
                .accessibilityIdentifier("editor.header.summary")
        }
    }
}
