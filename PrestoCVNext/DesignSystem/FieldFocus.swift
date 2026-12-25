import SwiftUI

/// The two focuses a field of a form answers to, both by the same name: the keyboard's, which holds the field the
/// person types in, and VoiceOver's, which the form moves to a field, such as back to the one Done closed (#479).
struct FieldFocus<Field: Hashable> {
    /// The keyboard's focus: the field the person types in.
    let keyboard: FocusState<Field?>.Binding
    /// VoiceOver's focus: the field VoiceOver reads.
    let voiceOver: AccessibilityFocusState<Field?>.Binding

    /// Puts the keyboard and VoiceOver in `field`.
    @MainActor
    func take(_ field: Field) {
        keyboard.wrappedValue = field
        voiceOver.wrappedValue = field
    }
}
