#if os(iOS)
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// The row that removes an entry, drawn in a row of a form in a window of the test's own (#698): its bin and its words are
/// in the red of the role that removes. In a row of a form the system draws the icon of a label in the tint and leaves
/// only the words to the role, so the bin showed in the accent beside red words.
@MainActor
@Suite("RemovalRowColour")
struct RemovalRowColourTests {
    @Test("The bin and the words of the row that removes are red, with no pixel in another colour",
          arguments: [UIUserInterfaceStyle.light, .dark])
    func binIsRedLikeTheWords(style: UIUserInterfaceStyle) throws {
        let row = ActionRow("editor.entry.delete.experience", sign: .remove) {}
        let pixels = try Pixels(of: Form { row }, in: style)
        // A coloured pixel whose red is not its strongest channel: the accent's teal, or any tint but red
        let otherColour = pixels.count { red, green, blue in
            max(red, green, blue) - min(red, green, blue) > 0.25 && max(green, blue) > red
        }
        let redPixels = pixels.count { red, green, blue in red - max(green, blue) > 0.25 }

        let message = "`\(otherColour)` pixels of the row that removes are in a colour that is not red in "
            + "\(style.name); the most colourful is `\(pixels.mostColourful.hex)`."

        #expect(otherColour == 0, Comment(rawValue: message))
        #expect(redPixels > 50, "The row that removes draws `\(redPixels)` red pixels in \(style.name).")
    }
}
#endif
