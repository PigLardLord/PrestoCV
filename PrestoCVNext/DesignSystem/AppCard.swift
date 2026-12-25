import SwiftUI

/// The app at the head of its settings: its icon, its name, its version and a line about it. It is a row of a form's
/// section, which gives it its ground, and one element for VoiceOver.
///
/// The icon is a picture of `PrestoCV.icon`, already rounded, in the image set `AppCardIcon`: the system gives an app
/// no way to draw its own icon. `docs/design/design-system.md` says how to make it again.
struct AppCard: View {
    private let name: String
    private let version: LocalizedStringKey
    private let tagline: LocalizedStringKey

    init(name: String, version: LocalizedStringKey, tagline: LocalizedStringKey) {
        self.name = name
        self.version = version
        self.tagline = tagline
    }

    var body: some View {
        SideBySide(.tileAndWords) {
            Image(ImageResource(name: "AppCardIcon", bundle: .main))
                .accessibilityIgnoresInvertColors()
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.tight) {
                Text(verbatim: name)
                    .font(.screenTitle)
                Group {
                    Text(version)
                        .textSelection(.enabled)
                    Text(tagline)
                }
                .font(.note)
                .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
