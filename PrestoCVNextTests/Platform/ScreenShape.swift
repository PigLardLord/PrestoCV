#if os(iOS)
import UIKit

/// How the window of a screen shown in process differs from a phone in portrait at the default text size. It is taller
/// than any device, since a form builds only the rows near the screen: a long form needs more height still. It is narrow
/// for SwiftUI at any width and on any simulator, as a phone is in both orientations: a wide window of an iPad would
/// show the list beside the editor.
struct ScreenShape {
    var width: CGFloat = 390
    var height: CGFloat = 2400
    var textSize: UIContentSizeCategory = .large
    var style: UIUserInterfaceStyle = .light

    static let phone = ScreenShape()
    static let phoneAtTheLargestText = ScreenShape(textSize: .accessibilityExtraExtraExtraLarge)
    /// Tall enough for the editor's form with a row or two in every section.
    static let longForm = ScreenShape(height: 4800)
    static let longFormAtTheLargestText = ScreenShape(height: 16000, textSize: .accessibilityExtraExtraExtraLarge)

    @MainActor
    func fit(_ window: UIWindow) {
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
        window.traitOverrides.horizontalSizeClass = .compact
        window.traitOverrides.preferredContentSizeCategory = textSize
        window.overrideUserInterfaceStyle = style
    }
}
#endif
