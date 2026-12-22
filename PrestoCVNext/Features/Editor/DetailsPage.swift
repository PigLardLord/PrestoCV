import PrestoCVPresentation
import SwiftUI

/// The page of the personal details (#696): where the text stands, then the CV's name, the person and how to reach
/// them. The card at the top of the form opens it, and so does the menu's Rename, which puts the keyboard in the CV's
/// name. It opens in the detail's stack on every screen, iPhone and iPad alike. Done puts the keyboard away, and
/// VoiceOver's focus goes back to the field Done closed (#479). The editor opens and closes the page.
struct DetailsPage: View {
    @Bindable var editor: EditorViewModel
    @FocusState private var focus: EditorField?
    @AccessibilityFocusState private var spoken: EditorField?
    /// The field VoiceOver goes back to once Done has put the keyboard away.
    @State private var afterDone = AfterDone<EditorField>()

    /// The focuses of the page's fields: the keyboard's and VoiceOver's.
    private var fieldFocus: FieldFocus<EditorField> {
        FieldFocus(keyboard: $focus, voiceOver: $spoken)
    }

    var body: some View {
        Form {
            // In the form, not in the bar: a bar does not grow with the text size, and a long status would be cut there
            Section {
                SaveStatusLine(status: editor.saveStatus)
            }
            DetailsSection(editor: editor, focus: fieldFocus)
        }
        .formStyle(.grouped)
        .readableScrollContent()
        .doneAboveTheKeyboard("editor.done", focus: DoneFields(typing: focus, in: fieldFocus), afterDone: $afterDone)
        // A problem with a field's text is named once the person leaves it, as in the form
        .onChange(of: focus) { left, _ in
            if let left { editor.fieldWasLeft(left) }
        }
        .navigationTitle(Text("editor.details"))
        .inlineNavigationTitle()
        // Around the Done bar, as the editor's form has its own: on the form alone, the identified form reaches under
        // the bar, and the accessibility hit test at Done found the form
        .accessibilityIdentifier("editor.details.page")
    }
}
