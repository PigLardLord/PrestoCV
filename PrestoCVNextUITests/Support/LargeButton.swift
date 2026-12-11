import UIKit

/// Apple's large button, as a UI test reads its frame (#643, HIG: Buttons, Layout).
enum LargeButton {
    /// The height at the default text size, about 50 points, with the room a frame read as a float and the system's own
    /// rounding take; the lower bound is the smallest tap target.
    static let height: ClosedRange<CGFloat> = 43.99...56
    /// The smallest tap target, 44 points, as a frame read as a float reaches it.
    static let tapTarget: CGFloat = 43.99
}
