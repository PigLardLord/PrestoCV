import PrestoCVPresentation
import SwiftUI

/// The summary, in a section of its own under the card (#696), with the header of its tile and no count: a field, empty
/// until the person writes in it, with no row that adds one.
struct SummarySection: View {
    @Bindable var editor: EditorViewModel
    let focus: FieldFocus<EditorField>

    var body: some View {
        Section {
            ParagraphField("editor.field.summary", text: $editor.content.summary, focus: focus, as: .summary)
                .fieldInput(EditorField.summary.input)
                .accessibilityIdentifier("editor.field.summary")
                .takesReviewed(.summary) { focus.take(.summary) }
                .id(EditorField.summary)
        } header: {
            EditorFormSection.summary.header(count: editor.count(of: .summary))
                .accessibilityIdentifier("editor.header.summary")
        }
    }
}
