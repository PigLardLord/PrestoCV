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

    /// A notice that leaves the top of a page once the person hides it
    case notice

    fileprivate var animation: Animation {
        switch self {
        case .fan: .spring(duration: 0.7, bounce: 0.3)
        case .quick: .easeInOut(duration: 0.2)
        case .notice: .easeInOut(duration: 0.3)
        case .statusChange: .easeInOut(duration: 0.25)
        }
    }
}

extension View {
    /// Animates the changes that follow `value`, unless the person asked for less motion: then the change shows at once.
    func motion<Value: Equatable>(_ motion: Motion, value: Value) -> some View {
        modifier(MotionModifier(motion: motion, value: value))
    }

    /// Comes and goes through the top edge, fading, where a change is animated (`Motion.notice`).
    func slidesFromTheTop() -> some View {
        transition(.move(edge: .top).combined(with: .opacity))
    }

    /// Lights up once each time `count` changes, so that the eye finds the view: a wash of the accent that fades. With
    /// Reduce Motion a ring stands around the view for as long, with no fade.
    func flash(on count: Int) -> some View {
        background { FlashLight(count: count) }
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

/// The light behind a view that flashes (`flash(on:)`), a little larger than the view.
private struct FlashLight: View {
    let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        light
            .keyframeAnimator(initialValue: 0.0, trigger: count) { view, strength in
                view.opacity(strength)
            } keyframes: { _ in
                if reduceMotion {
                    MoveKeyframe(1.0)
                    LinearKeyframe(1.0, duration: 1.2)
                    MoveKeyframe(0.0)
                } else {
                    LinearKeyframe(1.0, duration: 0.2)
                    LinearKeyframe(1.0, duration: 0.5)
                    LinearKeyframe(0.0, duration: 0.5)
                }
            }
            .padding(-Spacing.small)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var light: some View {
        let shape = RoundedRectangle(cornerRadius: CornerRadius.control, style: .continuous)
        if reduceMotion {
            shape.strokeBorder(.tint, lineWidth: SelectionRing.width)
        } else {
            shape.fill(.tint).opacity(Opacity.flash)
        }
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
