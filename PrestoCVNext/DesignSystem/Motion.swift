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

    /// Beats like a heart while `isBeating` is true and the app is in front. With Reduce Motion it stands still.
    func heartbeat(while isBeating: Bool) -> some View {
        modifier(HeartbeatModifier(isBeating: isBeating))
    }

    /// Bounces once each time `count` changes. With Reduce Motion it stands still.
    func bounce(on count: Int) -> some View {
        modifier(BounceModifier(count: count))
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

private struct HeartbeatModifier: ViewModifier {
    let isBeating: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            // A rest, a strong beat and a weak one, in 2.4 seconds
            content.keyframeAnimator(initialValue: 1.0, repeating: isBeating && scenePhase == .active) { heart, scale in
                heart.scaleEffect(scale)
            } keyframes: { _ in
                LinearKeyframe(1.0, duration: 1.44)
                LinearKeyframe(1.14, duration: 0.24, timingCurve: .easeInOut)
                LinearKeyframe(0.97, duration: 0.24, timingCurve: .easeInOut)
                LinearKeyframe(1.06, duration: 0.24, timingCurve: .easeInOut)
                LinearKeyframe(1.0, duration: 0.24, timingCurve: .easeInOut)
            }
        }
    }
}

private struct BounceModifier: ViewModifier {
    let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: 1.0, trigger: count) { view, scale in
                view.scaleEffect(scale)
            } keyframes: { _ in
                SpringKeyframe(1.3, duration: 0.2, spring: .snappy)
                SpringKeyframe(1.0, duration: 0.5, spring: .bouncy)
            }
        }
    }
}
