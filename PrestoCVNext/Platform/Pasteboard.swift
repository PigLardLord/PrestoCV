import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// How long a copy of a CV's text stays on the clipboard of an iPhone or iPad: time to switch to another app and paste.
private let personalCopyLifetime: Double = 5 * 60

/// Puts text of a CV on the clipboard of this device only, in place of what it held (#832): it is not offered to the
/// person's other devices, and on an iPhone or iPad it leaves the clipboard by itself. A Mac's clipboard has no expiry.
@MainActor
func copyPersonalTextToPasteboard(_ text: String) {
    #if os(iOS)
    UIPasteboard.general.setItems(
        [[UTType.utf8PlainText.identifier: text]],
        options: [.localOnly: true, .expirationDate: Date(timeIntervalSinceNow: personalCopyLifetime)]
    )
    #elseif os(macOS)
    NSPasteboard.general.prepareForNewContents(with: .currentHostOnly)
    NSPasteboard.general.setString(text, forType: .string)
    #endif
}

/// Puts the text on the system's clipboard in place of what it held, as the person's own copy.
@MainActor
func copyToPasteboard(_ text: String) {
    #if os(iOS)
    UIPasteboard.general.string = text
    #elseif os(macOS)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
    #endif
}
