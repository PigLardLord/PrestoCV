#if os(iOS)
import UIKit

/// The keyboard's notices, which a test posts as UIKit sends them.
@MainActor
enum KeyboardNotices {
    /// Posts one of the keyboard's notices for a keyboard below the window: no safe area changes, and with no time to
    /// animate.
    static func post(_ name: Notification.Name, in window: UIWindow) {
        let below = CGRect(x: 0, y: window.bounds.maxY, width: window.bounds.width, height: 300)
        NotificationCenter.default.post(name: name, object: nil, userInfo: [
            UIResponder.keyboardFrameBeginUserInfoKey: NSValue(cgRect: below),
            UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: below),
            UIResponder.keyboardAnimationDurationUserInfoKey: 0.0,
            UIResponder.keyboardAnimationCurveUserInfoKey: UIView.AnimationCurve.easeInOut.rawValue,
            UIResponder.keyboardIsLocalUserInfoKey: true,
        ])
    }
}
#endif
