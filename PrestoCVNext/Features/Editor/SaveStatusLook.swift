import PrestoCVPresentation
import SwiftUI

extension SaveProgress {
    /// The mark the design system draws for it under the CV's name: turning arrows while a save runs, a tick once the
    /// store holds the text.
    var mark: SaveStatusTitle.Mark {
        switch self {
        case .saving: .saving
        case .saved: .saved
        }
    }
}

extension View {
    /// Puts `title` in the page's bar with the save status of `editor` under it: the editor and its pages say it alike.
    func saveStatusTitle(_ title: Text, of editor: EditorViewModel) -> some View {
        saveStatusTitle(
            title, status: editor.saveStatus.words, isBrief: editor.saveStatus.isBrief,
            mark: editor.saveStatus.progress?.mark, statusIdentifier: "editor.status")
    }
}
