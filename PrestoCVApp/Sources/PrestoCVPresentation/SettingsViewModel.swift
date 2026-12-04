import Foundation
import Observation
import PrestoCVWorkflowPorts

/// The Settings sheet (#405): its groups in order and the rows of each, as codes the view words (R13). Every value comes
/// from the composition, so the sheet reads no bundle and no system setting itself (R17).
@MainActor
@Observable
public final class SettingsViewModel {

    /// The groups in order. Tips come second, and only while the store sells a tip, and Diagnostics last, and only while
    /// the trace of a test build records (`appear()`).
    public var groups: [SettingsGroup] {
        var groups = fixedGroups
        if isTipsOffered, let afterSupport = groups.firstIndex(where: { $0.kind == .support }).map({ $0 + 1 }) {
            groups.insert(SettingsGroup(kind: .tips, rows: [.tips]), at: afterSupport)
        }
        if isDiagnosticsOffered { groups.append(SettingsGroup(kind: .diagnostics, rows: [.diagnostics])) }
        return groups
    }
    /// Shown under the support row as written, also when it makes no mail link.
    public let supportAddress: String
    public let appName: String
    private let fixedGroups: [SettingsGroup]
    private var isDiagnosticsOffered = false
    private var isTipsOffered = false
    private var isAnswered = false
    private var asksStarted = 0
    @ObservationIgnored private let diagnostics: any DiagnosticsReading
    @ObservationIgnored private let tips: any TipsOffered

    /// A link the composition could not make (nil) leaves its row out, as an address that makes no mail link does, and
    /// Legal with no row is left out; Support stays, for the address.
    public init(
        supportAddress: String, privacyPolicy: URL?, sourceCode: URL?, version: String, build: String, appName: String,
        diagnostics: any DiagnosticsReading, tips: any TipsOffered
    ) {
        self.diagnostics = diagnostics
        self.tips = tips
        self.supportAddress = supportAddress
        self.appName = appName
        let source = sourceCode.map { [SettingsRow.sourceCode($0)] } ?? []
        fixedGroups = [
            SettingsGroup(kind: .support, rows: Self.mailLink(to: supportAddress).map { [.contactSupport($0)] } ?? []),
            privacyPolicy.map { SettingsGroup(kind: .legal, rows: [.privacyPolicy($0)]) },
            SettingsGroup(kind: .openSource, rows: [.openSourceStatement, .licences] + source),
            SettingsGroup(kind: .about, rows: [.version(version), .build(build)]),
        ].compactMap { $0 }
    }

    /// Asks, when the sheet appears, whether the Diagnostics row and the tips row are offered. Both fail closed: until
    /// the answer comes, and for every build that may not record or a store that sells no tip, the row is not there. A
    /// sheet whose call has applied an answer asks nothing more; the next sheet asks again. A call that finds no applied
    /// answer asks, even while an earlier ask is still waiting for the store (a task cancelled on a push to Licences),
    /// so two questions may be in flight at once. Both questions of a call run at once. An ask applies its answers only
    /// if its task was not cancelled (a cancelled store answers no) and no later ask has started since, so a late
    /// answer never overwrites a newer one.
    public func appear() async {
        guard !isAnswered else { return }
        asksStarted += 1
        let number = asksStarted
        async let diagnosticsOffered = diagnostics.isAvailable()
        async let tipsOffered = tips.isOnSale()
        let diagnosticsAnswer = await diagnosticsOffered
        let tipsAnswer = await tipsOffered
        guard !Task.isCancelled, number == asksStarted else { return }
        isDiagnosticsOffered = diagnosticsAnswer
        isTipsOffered = tipsAnswer
        isAnswered = true
    }

    /// A mail to the address with no subject and no body, so that nothing about the person or the device goes with it.
    private static func mailLink(to address: String) -> URL? {
        var link = URLComponents()
        link.scheme = "mailto"
        link.path = address
        return link.url
    }
}

/// One group of the sheet: what it is about and its rows, in order.
public struct SettingsGroup: Hashable, Sendable {
    public enum Kind: Hashable, Sendable { case support, tips, legal, openSource, about, diagnostics }

    public let kind: Kind
    public let rows: [SettingsRow]
}

/// A row of the sheet. A link opens outside the app; `licences` opens the Licences screen and `openSourceStatement` is
/// a text with no action. `tips` opens the tip jar. `diagnostics` opens the Diagnostics screen of a test build.
public enum SettingsRow: Hashable, Sendable {
    case contactSupport(URL)
    case privacyPolicy(URL)
    case openSourceStatement
    case licences
    case tips
    case sourceCode(URL)
    case version(String)
    case build(String)
    case diagnostics
}
