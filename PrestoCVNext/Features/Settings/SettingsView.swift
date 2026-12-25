import PrestoCVPresentation
import SwiftUI

/// The Settings sheet: the app's own card, then the groups and rows the model gives, in its order. Each row starts with
/// a coloured symbol tile. A link row leaves the app for the system's handler; Contact support, the tips, Licences and
/// Diagnostics open inside the sheet. It holds nothing to lose, so the close button and a swipe down close it alike.
/// It reads the notices when it opens, so the Licences screen keeps them while a notice is open.
struct SettingsView: View {
    let settings: SettingsViewModel
    let licences: LicencesViewModel
    let diagnostics: DiagnosticsViewModel
    let tips: TipJarViewModel
    let support: SupportViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AppCard(
                        name: settings.appName,
                        version: "settings.about.versionBuild \(settings.version) \(settings.build)",
                        tagline: "settings.about.tagline"
                    )
                    .accessibilityIdentifier("settings.app")
                }
                ForEach(settings.groups, id: \.kind) { group in
                    Section {
                        ForEach(group.rows, id: \.self, content: row)
                    } header: {
                        header(of: group.kind)
                    } footer: {
                        footer(of: group.kind)
                    }
                }
            }
            .formStyle(.grouped)
            .sheetTitleBar(
                Text("settings.title"), button: .closeMark, words: "export.close", actionIdentifier: "settings.done"
            ) {
                dismiss()
            }
        }
        .task { await licences.load() }
        .task { await settings.appear() }
        .presentationSizing(.form)
    }

    @ViewBuilder
    private func header(of kind: SettingsGroup.Kind) -> some View {
        switch kind {
        case .support: Text("settings.support.header")
        case .legal: Text("settings.legal.header")
        case .openSource: Text("settings.openSource.header")
        case .diagnostics: Text("diagnostics.group.header")
        case .tips: EmptyView()
        }
    }

    /// The support address under its row, as written, so it can be read and copied with no mail app, and the licence of
    /// the app under its open source rows.
    @ViewBuilder
    private func footer(of kind: SettingsGroup.Kind) -> some View {
        switch kind {
        case .support:
            Text("settings.support.footer \(settings.supportAddress)")
                .textSelection(.enabled)
                .accessibilityIdentifier("settings.support.footer")
        case .openSource:
            Text("settings.openSource.statement")
                .accessibilityIdentifier("settings.openSource.statement")
        case .tips, .legal, .diagnostics:
            EmptyView()
        }
    }

    @ViewBuilder
    private func row(_ row: SettingsRow) -> some View {
        switch row {
        case .contactSupport:
            PageLinkRow("settings.support.contact", symbol: .support, colour: .azure) { SupportView(support: support) }
                .accessibilityIdentifier("settings.contactSupport")
        case .privacyPolicy(let page):
            LinkRow(
                "settings.privacy", symbol: .privacy, colour: .azure, hint: "settings.privacy.hint", destination: page
            )
            .accessibilityIdentifier("settings.privacy")
        case .tips:
            PageLinkRow("settings.tips.title", symbol: .tips, colour: TileColour.pink) { TipJarView(tips: tips) }
                .accessibilityIdentifier("settings.tips")
        case .licences:
            PageLinkRow("settings.openSource.licences", symbol: .licences, colour: .grey) {
                LicencesView(licences: licences)
            }
            .accessibilityIdentifier("settings.licences")
        case .diagnostics:
            PageLinkRow("diagnostics.title", symbol: .diagnostics, colour: TileColour.green) {
                DiagnosticsView(diagnostics: diagnostics)
            }
            .accessibilityHint(Text("diagnostics.entry.hint"))
            .accessibilityIdentifier("settings.diagnostics")
        case .sourceCode(let page):
            LinkRow(
                "settings.openSource.source", symbol: .sourceCode, colour: .ink,
                hint: "settings.openSource.source.hint", destination: page
            )
            .accessibilityIdentifier("settings.source")
        }
    }
}
