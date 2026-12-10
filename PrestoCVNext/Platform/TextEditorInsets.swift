import SwiftUI

/// Where the system's text editor puts its first letter: the inset of its text container and the padding of its line.
/// A placeholder laid over the editor reads it, so that it does not move when the person starts to type. It is a fact
/// of the platform's editor, not a measure of the app's look.
enum TextEditorInsets {
    static let firstLetter = EdgeInsets(top: 8, leading: 5, bottom: 0, trailing: 5)
}
