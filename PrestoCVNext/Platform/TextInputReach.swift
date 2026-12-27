import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The way from a field to its own text input, for a tap on the field beside its text: the tap puts the cursor in the
/// text input as a touch of the text does, by making it the first responder, and the form's focus follows by itself.
///
/// A field keeps one for as long as it lives and lays its marker behind itself with `textInput(reachedBy:)`. Such a tap
/// does not go through SwiftUI's focus. A focus state that a field declares for itself makes SwiftUI draw the field
/// again in a loop when its page opens right after the app's start, and the app stands still meanwhile (#945). A name
/// given to the form's focus is dropped on an iPad, in a form with some rows, until the person has touched the text
/// input itself.
///
/// On a Mac it reaches nothing, and the tap moves the form's focus by the field's name.
@MainActor
final class TextInputReach {
    #if os(iOS)
    /// The view that lies behind the field, with the field's frame.
    fileprivate weak var marker: UIView?
    #endif

    /// Starts typing in the field: in its text input itself, and, where none is reached, by giving the form's focus
    /// the field's name.
    func startTyping<Focus: Hashable>(orMove focus: FocusState<Focus?>.Binding, to name: Focus) {
        if !startTyping() {
            focus.wrappedValue = name
        }
    }

    /// Puts the cursor in the field's text input: the one whose center lies in the field's frame, among the views
    /// around the field's marker up to the scroll view of the form.
    /// - Returns: Whether the text input has the keyboard now. False when the field shows no text input, or the input
    ///   refuses the keyboard.
    func startTyping() -> Bool {
        #if os(iOS)
        guard let marker, let window = marker.window else { return false }
        let field = marker.convert(marker.bounds, to: window)
        var ancestor = marker.superview
        while let view = ancestor, !(view is UIScrollView) {
            if let input = view.textInput(in: field, of: window) {
                return input.becomeFirstResponder()
            }
            ancestor = view.superview
        }
        return false
        #else
        return false
        #endif
    }
}

extension View {
    /// Lets `reach` find the text input of this field: lays an unseen marker with the field's frame behind it, which
    /// takes no touch. On a Mac the field is left as it is.
    func textInput(reachedBy reach: TextInputReach) -> some View {
        #if os(iOS)
        background {
            TextInputMarker(reach: reach)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        #else
        self
        #endif
    }
}

#if os(iOS)
/// Sits behind a field, with its frame, and tells the field's reach where it is.
private struct TextInputMarker: UIViewRepresentable {
    let reach: TextInputReach

    func makeUIView(context: Context) -> UIView {
        let marker = UIView()
        marker.isUserInteractionEnabled = false
        marker.accessibilityElementsHidden = true
        return marker
    }

    // SwiftUI runs this right after it makes the marker (`TextInputReachTests` fails if it does not), and again if it
    // gives the marker another reach
    func updateUIView(_ marker: UIView, context: Context) {
        reach.marker = marker
    }
}

private extension UIView {
    /// The first text input among the views inside this one whose center lies in `field`, given in the coordinates of
    /// `window`.
    func textInput(in field: CGRect, of window: UIWindow) -> UIView? {
        for subview in subviews {
            if subview is UITextField || subview is UITextView {
                let frame = subview.convert(subview.bounds, to: window)
                if field.contains(CGPoint(x: frame.midX, y: frame.midY)) {
                    return subview
                }
            } else if let input = subview.textInput(in: field, of: window) {
                return input
            }
        }
        return nil
    }
}
#endif
