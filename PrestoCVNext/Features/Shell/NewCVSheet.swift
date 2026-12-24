import PrestoCVPresentation
import SwiftUI

/// The ways to start another CV, which "+" in the sidebar opens at half height: the same choices as the first run,
/// without its welcome, and a line saying that the CV stays on the device. The X at the leading side closes it.
struct NewCVSheet: View {
    let firstRun: FirstRunViewModel
    /// The person chose a way to start; the presenter closes the sheet and then opens it.
    let choose: (StartChoice) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    StartChoicesView(firstRun: firstRun, choose: choose)
                    Text("start.footer")
                        .footerTextStyle()
                }
                .screenColumn(.standalone)
            }
            // On a wide screen the empty list beside it offers the same choices
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("start.sheet")
            .sheetTitleBar(
                Text("start.title"), button: .closeMark, words: "export.close", actionIdentifier: "start.cancel"
            ) {
                dismiss()
            }
        }
        .sheetDetents()
    }
}
