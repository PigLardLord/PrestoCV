import PrestoCVPresentation
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// How long a copy of a CV's text stays on the clipboard of an iPhone or iPad: time to switch to another app and paste.
private let personalCopyLifetime: Double = 5 * 60

/// The mark of a text this app copied: a kind of its own beside the text, empty, which every other app passes over. The
/// import reads it among the kinds of the clipboard's items, so that it never offers to import a phrase, or an address,
/// the person copied here (#1070). It stays with the copy, also once the app was closed.
enum OwnCopy {
    static let kind = "com.PigLardLord.prestocv.own-copy"
}

/// Puts text of a CV on the clipboard of this device only, in place of what it held (#832): it is not offered to the
/// person's other devices, and on an iPhone or iPad it leaves the clipboard by itself. A Mac's clipboard has no expiry.
@MainActor
func copyPersonalTextToPasteboard(_ text: String) {
    #if os(iOS)
    UIPasteboard.general.setItems(
        [[UTType.utf8PlainText.identifier: text, OwnCopy.kind: Data()]],
        options: [.localOnly: true, .expirationDate: Date(timeIntervalSinceNow: personalCopyLifetime)]
    )
    #elseif os(macOS)
    NSPasteboard.general.prepareForNewContents(with: .currentHostOnly)
    NSPasteboard.general.setString(text, forType: .string)
    NSPasteboard.general.setData(Data(), forType: NSPasteboard.PasteboardType(OwnCopy.kind))
    #endif
}

/// Puts the text on the system's clipboard in place of what it held, as the person's own copy.
@MainActor
func copyToPasteboard(_ text: String) {
    copy(text, to: .general)
}

#if os(iOS)
/// Puts the text on `pasteboard` in place of what it held, with the mark of this app's copies.
@MainActor
func copy(_ text: String, to pasteboard: UIPasteboard) {
    pasteboard.setItems([[UTType.utf8PlainText.identifier: text, OwnCopy.kind: Data()]])
}
#elseif os(macOS)
/// Puts the text on `pasteboard` in place of what it held, with the mark of this app's copies.
@MainActor
func copy(_ text: String, to pasteboard: NSPasteboard) {
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)
    pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType(OwnCopy.kind))
}
#endif

/// The system's clipboard, where the phrases to copy go.
struct SystemClipboard: TextCopying {
    func copy(_ text: String) { copyToPasteboard(text) }
}

#if DEBUG
/// Puts the text on the system's clipboard as a copy made in another app, without the mark of this app's copies: what a
/// Debug build launched with `-PrestoCVNextPasteboard` has to paste into the import.
@MainActor
func copyToPasteboardAsAnotherApp(_ text: String) {
    #if os(iOS)
    UIPasteboard.general.string = text
    #elseif os(macOS)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
    #endif
}
#endif
