import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

extension View {
    /// Keeps `offers` true while the system's clipboard holds a text or a PDF, what the import's paste button takes,
    /// and false otherwise, so that the button shows only when a paste brings something. It asks again each time the
    /// scene becomes active (on a Mac, the app), as another app may have copied meanwhile, and on iOS each time the
    /// app's own copy changes the clipboard. The system tells no app of another app's copy, and an app beside another
    /// on an iPad stays active: a copy made there shows Paste once this app has left the screen and come back.
    func clipboardOffersImport(_ offers: Binding<Bool>) -> some View {
        modifier(ClipboardOffer(offers: offers))
    }
}

/// What the clipboard holds for the import. It reads only the kinds of the clipboard's items, never what they hold, so
/// the system shows no paste prompt and no notice of a paste. A text this app copied (`OwnCopy`), such as an example
/// phrase, is no CV to import.
enum ImportClipboard {
    #if os(iOS)
    /// Whether the clipboard holds a text or a PDF that another app put there.
    @MainActor
    static func offersImport(_ pasteboard: UIPasteboard) -> Bool {
        guard !pasteboard.contains(pasteboardTypes: [OwnCopy.kind]) else { return false }
        return pasteboard.hasStrings || pasteboard.contains(pasteboardTypes: [UTType.pdf.identifier])
    }
    #elseif os(macOS)
    /// Whether the clipboard holds a text or a PDF that another app put there.
    @MainActor
    static func offersImport(_ pasteboard: NSPasteboard) -> Bool {
        guard pasteboard.availableType(from: [NSPasteboard.PasteboardType(OwnCopy.kind)]) == nil else { return false }
        return pasteboard.availableType(from: [.string, .pdf]) != nil
    }
    #endif
}

/// Asks the clipboard whenever its content may have changed, and hands the answer over.
private struct ClipboardOffer: ViewModifier {
    @Binding var offers: Bool
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active { offers = ImportClipboard.offersImport(.general) }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
                offers = ImportClipboard.offersImport(.general)
            }
        #elseif os(macOS)
        // A Mac's window stays active while another app is in front, so the app's own return is the sign
        content
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active { offers = ImportClipboard.offersImport(.general) }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                offers = ImportClipboard.offersImport(.general)
            }
        #endif
    }
}
