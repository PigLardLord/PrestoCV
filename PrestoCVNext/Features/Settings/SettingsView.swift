import PrestoCVPresentation
import SwiftUI

/// The Settings sheet: the groups and rows the model gives, in its order. A link row leaves the app for the system's
/// handler, Contact support, Licences and Diagnostics open inside the sheet, and the values can be selected to quote them.
/// It holds nothing to lose, so Done and a swipe down close it alike. It reads the notices when it opens, so the Licences
/// screen keeps them while a notice is open.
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
                Text("settings.title"), button: .close, words: "settings.done", actionIdentifier: "settings.done"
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
        case .about: Text("settings.about.header \(settings.appName)")
        case .diagnostics: Text("diagnostics.group.header")
        case .tips: EmptyView()
        }
    }

    /// The support address under its row, as written, so it can be read and copied with no mail app.
    @ViewBuilder
    private func footer(of kind: SettingsGroup.Kind) -> some View {
        switch kind {
        case .support:
            Text("settings.support.footer \(settings.supportAddress)")
                .textSelection(.enabled)
                .accessibilityIdentifier("settings.support.footer")
        case .tips, .legal, .openSource, .about, .diagnostics:
            EmptyView()
        }
    }

    @ViewBuilder
    private func row(_ row: SettingsRow) -> some View {
        switch row {
        case .contactSupport:
            PageLinkRow("settings.support.contact") { SupportView(support: support) }
                .accessibilityIdentifier("settings.contactSupport")
        case .privacyPolicy(let page):
            LinkRow("settings.privacy", hint: "settings.privacy.hint", destination: page)
                .accessibilityIdentifier("settings.privacy")
        case .tips:
            PageLinkRow("settings.tips.title") { TipJarView(tips: tips) }
                .accessibilityIdentifier("settings.tips")
        case .openSourceStatement:
            Text("settings.openSource.statement")
                .accessibilityIdentifier("settings.openSource.statement")
        case .licences:
            PageLinkRow("settings.openSource.licences") { LicencesView(licences: licences) }
                .accessibilityIdentifier("settings.licences")
        case .diagnostics:
            PageLinkRow("diagnostics.title") { DiagnosticsView(diagnostics: diagnostics) }
                .accessibilityHint(Text("diagnostics.entry.hint"))
                .accessibilityIdentifier("settings.diagnostics")
        case .sourceCode(let page):
            LinkRow("settings.openSource.source", hint: "settings.openSource.source.hint", destination: page)
                .accessibilityIdentifier("settings.source")
        case .version(let version):
            NamedValueRow("settings.about.version", value: version)
                .accessibilityIdentifier("settings.version")
        case .build(let build):
            NamedValueRow("settings.about.build", value: build)
                .accessibilityIdentifier("settings.build")
        }
    }
}
