#if os(iOS)
import Testing
import UIKit
@testable import PrestoCV

/// The import shows Paste only while the clipboard holds what a paste brings: a text or a PDF (#640). Each test asks a
/// clipboard of its own, which no other app or test writes.
@Suite("What the clipboard offers the import")
@MainActor
struct ImportClipboardTests {

    @Test("An empty clipboard offers nothing to paste")
    func anEmptyClipboardOffersNothing() {
        withClipboard { clipboard in
            #expect(!ImportClipboard.offersImport(clipboard))
        }
    }

    @Test("A text on the clipboard is offered")
    func aTextIsOffered() {
        withClipboard { clipboard in
            clipboard.string = "Analyst at Example Engines"
            #expect(ImportClipboard.offersImport(clipboard))
        }
    }

    @Test("A PDF on the clipboard, as Files copies one, is offered")
    func aPDFIsOffered() {
        withClipboard { clipboard in
            clipboard.setData(Data("%PDF-1.7".utf8), forPasteboardType: "com.adobe.pdf")
            #expect(ImportClipboard.offersImport(clipboard))
        }
    }

    @Test("An image alone is nothing the import takes")
    func anImageIsNotOffered() {
        withClipboard { clipboard in
            clipboard.setData(Data([0x89, 0x50, 0x4E, 0x47]), forPasteboardType: "public.png")
            #expect(!ImportClipboard.offersImport(clipboard))
        }
    }

    @Test("A text the app itself copied, such as an example phrase, is not offered, and can still be pasted")
    func anOwnCopyIsNotOffered() {
        withClipboard { clipboard in
            copy("Preparo gli ordini.", to: clipboard)
            #expect(clipboard.string == "Preparo gli ordini." && !ImportClipboard.offersImport(clipboard))
            clipboard.string = "Analyst at Example Engines"
            #expect(ImportClipboard.offersImport(clipboard), "Another app's copy takes its place")
        }
    }

    private func withClipboard(_ check: (UIPasteboard) -> Void) {
        let clipboard = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: clipboard.name) }
        check(clipboard)
    }
}
#endif
