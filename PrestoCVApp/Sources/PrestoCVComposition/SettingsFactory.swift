import Foundation
import PrestoCVIntegration
import PrestoCVPresentation
import PrestoCVWorkflowPorts

/// Makes the view models of the Settings sheet (#405), its Licences screen (#504), its Contact support screen (#621) and
/// the Diagnostics screen of a test build (#405) from what the launch read about the app, so that none reads a bundle
/// itself (R17).
@MainActor
public struct SettingsFactory {
    /// What the sheet shows about the app, chosen by `launch`.
    struct Facts {
        let supportAddress: String
        /// Nil when the composition could not make the link: the row is then left out
        let privacyPolicy: URL?
        /// A prestocv.app page about the source, never the code host itself (#504)
        let sourceCode: URL?
        let version: String
        let build: String
        let appName: String
        /// Reads the bytes of the notices file the app bundles, each time the Licences screen asks
        let notices: @Sendable () async throws -> Data
    }

    private let facts: Facts
    private let trace: TraceAccess
    private let tips: any TipsListening
    private let support: any SupportFileReading
    private let mail: any MailAvailability

    /// - Parameters:
    ///   - trace: The gate and the stored runs of a test build's trace, which `TraceDiagnostics` adapts.
    ///   - support: The support file over the record of the process (`RecordSupportFile`).
    ///   - mail: Whether this device can write a mail, which the app's platform layer answers.
    init(facts: Facts, trace: TraceAccess, tips: any TipsListening, support: any SupportFileReading, mail: any MailAvailability) {
        self.facts = facts
        self.trace = trace
        self.tips = tips
        self.support = support
        self.mail = mail
    }

    public func makeSettings() -> SettingsViewModel {
        SettingsViewModel(
            supportAddress: facts.supportAddress, privacyPolicy: facts.privacyPolicy, sourceCode: facts.sourceCode,
            version: facts.version, build: facts.build, appName: facts.appName, diagnostics: TraceDiagnostics(access: trace)
        )
    }

    public func makeLicences() -> LicencesViewModel {
        LicencesViewModel(reading: LicenceNoticesFile(contents: facts.notices))
    }

    /// - Parameter subject: Words the subject of the mail with the file from the app's version and build, in the app's
    ///   language (R13).
    public func makeSupport(subject: (_ version: String, _ build: String) -> String) -> SupportViewModel {
        SupportViewModel(
            reading: support, mail: mail, supportAddress: facts.supportAddress, subject: subject(facts.version, facts.build)
        )
    }

    /// How long the tip jar waits for the store before it says the store cannot be reached: long enough for a slow network,
    /// short enough that a store that never answers does not hold the screen on loading.
    static let tipsReadLimit = Duration.seconds(15)

    public func makeTips() -> TipJarViewModel {
        TipJarViewModel(selling: tips, clock: ContinuousClock(), limit: Self.tipsReadLimit)
    }

    /// Each screen gets an adapter of its own, and with it copies of its own: a screen open in two windows never removes
    /// the files the other offers.
    public func makeDiagnostics() -> DiagnosticsViewModel {
        DiagnosticsViewModel(reading: TraceDiagnostics(access: trace))
    }
}
