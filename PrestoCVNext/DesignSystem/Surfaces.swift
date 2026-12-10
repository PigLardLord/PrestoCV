import SwiftUI

// What lies under or around content: the glass of a bar's main button, the shadow of a page, the dress of the system's
// paste button. A screen names one of these and never a glass style, a shadow, a material, or the size or the shape of
// a control: the surface family of `LookValuesTests` refuses them outside the folder. A surface lands here with its
// first user.

/// The shadow under a page that lies on the screen
private enum PageShadow {
    static let opacity: Double = 0.15
    static let radius: CGFloat = 12
    static let drop: CGFloat = 8
}

extension View {
    /// The look of the one main action of a screen when it stands in a bar: the system's prominent glass, filled with
    /// `filledControl`, on which the system's white label reads (`FilledControlColourTests`).
    func prominentBarButton() -> some View {
        buttonStyle(.glassProminent)
            .tint(.filledControl)
    }

    /// The shadow of a page that lies on the screen, such as the preview of the PDF.
    func pageShadow() -> some View {
        shadow(color: .black.opacity(PageShadow.opacity), radius: PageShadow.radius, y: PageShadow.drop)
    }

    /// The dress of the system's paste button: its title beside its icon, on a quiet grey, with the shape and the size
    /// of an action and the height of a tap target. The system's paste button takes no button style: its tint is its
    /// fill, under white words (`PasteFillColourTests`). The control itself stays in `Platform`: only the system's own
    /// button may read the clipboard without a question.
    func pasteButtonDress() -> some View {
        labelStyle(.titleAndIcon)
            .tint(.pasteButton)
            .buttonBorderShape(.action)
            .controlSize(.extraLarge)
            .frame(minHeight: TapTarget.minimumHeight)
    }
}
