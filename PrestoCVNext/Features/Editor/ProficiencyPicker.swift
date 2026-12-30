import PrestoCVPresentation
import SwiftUI

/// The level of a language, as a menu: none, or one of the levels the editor offers by their codes, which this view
/// words (R13).
struct ProficiencyPicker: View {
    @Binding var proficiency: String
    /// Whether the language stands in the same row, as in the form; on a page of its own the level has its row.
    let sharesItsRow: Bool

    var body: some View {
        // The level is the person's own value, not an action: the menu shows it in grey, and still opens on a tap
        ValueMenu(
            "editor.field.proficiency", selection: $proficiency, form: .quietValue, sharesItsRow: sharesItsRow
        ) {
            Text("editor.choice.none").tag("")
            ForEach(EditorChoices.proficiencies, id: \.self) { code in
                Self.words(of: code).tag(code)
            }
        }
    }

    /// The words of a level by its code; a code the editor does not offer shows as it is. The row of a language on a
    /// narrow screen shows its level in the same words.
    static func words(of code: String) -> Text {
        switch code {
        case "a1": Text("editor.proficiency.a1")
        case "a2": Text("editor.proficiency.a2")
        case "b1": Text("editor.proficiency.b1")
        case "b2": Text("editor.proficiency.b2")
        case "c1": Text("editor.proficiency.c1")
        case "c2": Text("editor.proficiency.c2")
        case "native": Text("editor.proficiency.native")
        default: Text(verbatim: code)
        }
    }
}
