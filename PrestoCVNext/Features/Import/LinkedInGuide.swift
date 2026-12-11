import SwiftUI

extension View {
    /// The import of LinkedIn's data archive (#166): the four steps to download it from LinkedIn in a sheet while
    /// `showingGuide` is true, whose Choose the ZIP closes it and, once it has closed, opens the picker of files for
    /// the ZIP. The picker hands over the file chosen unread (`onPick`), or tells that the system could not hand one
    /// over (`onFailure`). Cancel, in the sheet or in the picker, hands over nothing.
    ///
    /// The sheet and the picker hang from a view of their own behind the screen, so that the picker of the archive
    /// never shares a view with the screen's picker of a PDF.
    func linkedInArchiveImport(showingGuide: Binding<Bool>, onPick: @escaping (URL) -> Void,
                               onFailure: @escaping () -> Void) -> some View {
        modifier(LinkedInArchiveImport(showingGuide: showingGuide, onPick: onPick, onFailure: onFailure))
    }
}

private struct LinkedInArchiveImport: ViewModifier {
    @Binding var showingGuide: Bool
    let onPick: (URL) -> Void
    let onFailure: () -> Void
    /// The person chose to pick the ZIP in the guide, which opens the picker once the guide has closed
    @State private var choseTheZip = false
    /// Whether the system's picker of files is open, for the ZIP
    @State private var choosingArchive = false

    func body(content: Content) -> some View {
        content.background {
            Color.clear
                .sheet(isPresented: $showingGuide, onDismiss: openThePicker) {
                    LinkedInGuideSheet {
                        choseTheZip = true
                        showingGuide = false
                    }
                }
                .background {
                    Color.clear
                        .archiveFileImporter(isPresented: $choosingArchive, onPick: onPick, onFailure: onFailure)
                }
        }
    }

    private func openThePicker() {
        guard choseTheZip else { return }
        choseTheZip = false
        choosingArchive = true
    }
}

/// The four steps to download LinkedIn's data archive, as LinkedIn's help names its menus, then Choose the ZIP; a
/// footer says that only the profile is read, on the device. Cancel closes it.
struct LinkedInGuideSheet: View {
    /// The person chose to pick the ZIP; the presenter closes the sheet.
    let choose: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("import.linkedin.step1")
                        .accessibilityIdentifier("import.linkedin.step1")
                    Text("import.linkedin.step2")
                        .accessibilityIdentifier("import.linkedin.step2")
                    Text("import.linkedin.step3")
                        .accessibilityIdentifier("import.linkedin.step3")
                    Text("import.linkedin.step4")
                        .accessibilityIdentifier("import.linkedin.step4")
                } footer: {
                    Text("import.linkedin.footer")
                        .footerTextStyle()
                        .accessibilityIdentifier("import.linkedin.footer")
                }
                Section {
                    Button("import.linkedin.choose", action: choose)
                        .accessibilityIdentifier("import.linkedin.choose")
                }
            }
            .accessibilityIdentifier("import.linkedin.steps")
            .navigationTitle(Text("import.linkedin.title"))
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("import.cancel") { dismiss() }
                        .accessibilityIdentifier("import.linkedin.cancel")
                }
            }
        }
        // A medium sheet at an accessibility size shows one step
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationSizing(.form)
    }
}
