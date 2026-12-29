#if os(iOS)
import UIKit

/// How the window of a screen shown in process differs from a phone in portrait at the default text size. It is taller
/// than any device, since a form builds only the rows near the screen: a long form needs more height still. It is narrow
/// for SwiftUI at any width and on any simulator, as a phone is in both orientations, unless a test asks for the wide
/// one of an iPad, which shows the list beside the editor.
struct ScreenShape {
    var width: CGFloat = 390
    var height: CGFloat = 2400
    var textSize: UIContentSizeCategory = .large
    var style: UIUserInterfaceStyle = .light
    var widthClass: UIUserInterfaceSizeClass = .compact

    static let phone = ScreenShape()
    static let phoneAtTheLargestText = ScreenShape(textSize: .accessibilityExtraExtraExtraLarge)
    /// Tall enough for the editor's form with a row or two in every section.
    static let longForm = ScreenShape(height: 4800)
    static let longFormAtTheLargestText = ScreenShape(height: 16000, textSize: .accessibilityExtraExtraExtraLarge)

    /// An iPad held sideways, larger than any, with the column of the CV's page beside the form: the column asks for a
    /// screen wider than tall. For tests on an iPad: an iPhone never shows the column.
    static let padSideways = ScreenShape(width: 2500, height: 2400, widthClass: .regular)

    @MainActor
    func fit(_ window: UIWindow) {
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
        window.traitOverrides.horizontalSizeClass = widthClass
        window.traitOverrides.preferredContentSizeCategory = textSize
        window.overrideUserInterfaceStyle = style
    }
}
#endif
