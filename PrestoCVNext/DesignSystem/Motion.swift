import SwiftUI

/// The animations of the app. A screen names one and never writes a curve or a duration: the motion family of
/// `LookValuesTests` refuses them outside this file. A case lands here with its first user.
enum Motion {
    /// The covers of the welcome, which open like a fan once, with a small overshoot
    case fan
    /// A small change of state in place, such as a preview that dims while it is made again
    case quick
    /// The save status that turns into the next one under the open CV's name: the words and the mark cross-fade
    case statusChange

    fileprivate var animation: Animation {
        switch self {
        case .fan: .spring(duration: 0.7, bounce: 0.3)
        case .quick: .easeInOut(duration: 0.2)
        case .statusChange: .easeInOut(duration: 0.25)
        }
    }
}

extension View {
    /// Animates the changes that follow `value`, unless the person asked for less motion: then the change shows at once.
    func motion<Value: Equatable>(_ motion: Motion, value: Value) -> some View {
        modifier(MotionModifier(motion: motion, value: value))
    }
}

private struct MotionModifier<Value: Equatable>: ViewModifier {
    let motion: Motion
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : motion.animation, value: value)
    }
}
