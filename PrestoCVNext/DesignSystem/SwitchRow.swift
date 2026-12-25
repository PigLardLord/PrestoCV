import SwiftUI

/// A switch with its label, at least as tall as a tap target. The label is words (`Text`, `WholeWordsText`): the
/// label family of `LookValuesTests` reads it as it reads the label of a `Toggle`.
struct SwitchRow<Label: View>: View {
    @Binding private var isOn: Bool
    private let label: Label
    /// The form of a row of a form: the system's row gives it its height, at least a tap target.
    private var isInASystemRow = false

    /// A switch in a row of a form, as tall as the rows beside it.
    init(inFormRow isOn: Binding<Bool>, @ViewBuilder label: () -> Label) {
        _isOn = isOn
        self.label = label()
        isInASystemRow = true
    }

    init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) {
        _isOn = isOn
        self.label = label()
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            label
        }
        .frame(minHeight: isInASystemRow ? nil : TapTarget.minimumHeight)
    }
}
