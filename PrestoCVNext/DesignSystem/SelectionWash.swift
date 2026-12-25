import SwiftUI

extension View {
    /// The look of the selected row of a list beside its page, such as the open CV in an iPad's sidebar: a light wash
    /// of the accent in place of the system's full fill (#694). Its lines are all in the colour of text, because the
    /// grey of the second lines reads under 4.5:1 on the wash. A row that is not selected stays as the system draws it.
    func selectionWash(_ isSelected: Bool) -> some View {
        modifier(SelectionWash(isSelected: isSelected))
    }
}

extension EnvironmentValues {
    /// Whether a row stands on the wash of the selected row. A line that is grey elsewhere (`ListRow`, `StatusLine`)
    /// reads it and takes the colour of text: a sidebar's row draws `.secondary` grey whatever style is set around it.
    @Entry var isOnSelectionWash = false
}

private struct SelectionWash: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        content
            // On its own full fill the system draws the texts of a selected row in white
            .environment(\.backgroundProminence, .standard)
            .environment(\.isOnSelectionWash, isSelected)
            .listRowBackground(isSelected ? Color.accentWash : nil)
    }
}
