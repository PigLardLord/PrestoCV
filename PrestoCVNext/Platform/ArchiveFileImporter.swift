import SwiftUI
import UniformTypeIdentifiers

extension View {
    /// The system's picker of files, for one ZIP: LinkedIn's data archive (#166). It hands over the file picked unread,
    /// or tells that the system could not hand one over; Cancel hands over nothing.
    ///
    /// A Debug build launched with an archive for the UI tests shows a stand-in instead (`archivePickerStandIn`): the
    /// simulator's picker shows only the files of its own folders. The stand-in hands over its file once it has closed,
    /// so that what follows, the reading layer or an alert, shows over the screen.
    func archiveFileImporter(isPresented: Binding<Bool>, onPick: @escaping (URL) -> Void,
                             onFailure: @escaping () -> Void) -> some View {
        modifier(ArchiveFileImporter(isPresented: isPresented, onPick: onPick, onFailure: onFailure))
    }
}

private struct ArchiveFileImporter: ViewModifier {
    @Binding var isPresented: Bool
    let onPick: (URL) -> Void
    let onFailure: () -> Void
    #if DEBUG
    @Environment(\.archivePickerStandIn) private var standIn
    /// How the stand-in ended, kept until it has closed: the file chosen, or nil for a failure
    @State private var standInEnd: URL??
    #endif

    func body(content: Content) -> some View {
        #if DEBUG
        if let standIn {
            content.sheet(isPresented: $isPresented, onDismiss: tellStandInEnd) {
                ArchivePickerStandIn(file: standIn) { end in
                    standInEnd = end
                    isPresented = false
                }
            }
        } else {
            systemPicker(content)
        }
        #else
        systemPicker(content)
        #endif
    }

    private func systemPicker(_ content: Content) -> some View {
        content.fileImporter(isPresented: $isPresented, allowedContentTypes: [.zip],
                             allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { onPick(url) }
            case .failure:
                onFailure()
            }
        }
    }

    #if DEBUG
    private func tellStandInEnd() {
        let end = standInEnd
        standInEnd = nil
        switch end {
        case .some(.some(let url)): onPick(url)
        case .some(.none): onFailure()
        case .none: break
        }
    }
    #endif
}

// MARK: - The stand-in of the UI tests

#if DEBUG
extension EnvironmentValues {
    /// The ZIP a stand-in of the picker of LinkedIn's archive hands over, in place of the system's picker of files: set
    /// at the root of a Debug build that was launched with the UI tests' argument for it.
    @Entry var archivePickerStandIn: URL?
}

/// What the UI tests see in place of the system's picker of files: the ways it ends. Its texts are for the tests, in no
/// catalog.
private struct ArchivePickerStandIn: View {
    let file: URL
    /// The file chosen, or nil for a picker that could not hand one over
    let end: (URL?) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Button { end(file) } label: { Text(verbatim: "Choose") }
                .accessibilityIdentifier("archive.standIn.choose")
            Button { end(nil) } label: { Text(verbatim: "Fail") }
                .accessibilityIdentifier("archive.standIn.fail")
            Button(role: .cancel) { dismiss() } label: { Text(verbatim: "Cancel") }
                .accessibilityIdentifier("archive.standIn.cancel")
        }
    }
}
#endif
