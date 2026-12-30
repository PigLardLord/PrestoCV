import CVDrafting
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// Composes the profile of a CV from what its person told the coach (#993), kept beside the CV, with no model and no
/// network. A CV with nothing beside it, made by hand or imported, has none.
public struct ComposedProfileWorkflow: ProfileComposing {
    private let records: any CoachRecordStore
    private let texts: any ProfileTextsReading
    private let offered: @Sendable () async -> Bool

    /// - Parameters:
    ///   - records: What each CV made with the coach keeps beside it. Its market is the language of a CV that says
    ///     none, and the variety of one that names only its language, such as the Portuguese of Portugal. With none the
    ///     texts are those of the CV's own language, and a CV that says none either is composed without them.
    ///   - offered: Whether this build offers the profile. It may wait for the store's answer.
    public init(records: any CoachRecordStore, texts: any ProfileTextsReading,
                offered: @escaping @Sendable () async -> Bool) {
        self.records = records
        self.texts = texts
        self.offered = offered
    }

    @concurrent public func composer(for cv: CV) async -> ProfileComposer? {
        guard await offered(), let record = await records.record(of: cv.id) else { return nil }
        let known: ProfileTexts? = if let tag = tag(of: cv, in: record.market) {
            await texts.texts(for: tag)
        } else {
            nil
        }
        // A text cut off is found by the rule of the corrections (`OwnTextCorrectionWorkflow`): there is one
        let language = CorrectionLanguage(of: cv.language, in: record.market)
        return ProfileComposer(
            answers: ProfileAnswers(record), declined: record.profile?.declined, texts: known
        ) { text in
            language.map { CutOffText.isCutOff(text, in: $0) } ?? false
        }
    }

    @concurrent public func keepDeclined(_ sentences: [String]?, for cv: CVID) async throws(CoachRecordFailure) {
        try await records.change(recordOf: cv) { record in
            var profile = record.profile ?? ProfileRecord(qualities: [], aboutThem: nil, declined: nil)
            profile.declined = sentences
            record.profile = profile
        }
    }

    private func tag(of cv: CV, in market: Market?) -> String? {
        guard let language = cv.language?.tag else { return market?.rawValue }
        guard let market, market.rawValue.hasPrefix(language + "-") else { return language }
        return market.rawValue
    }
}

private extension ProfileAnswers {
    init(_ record: CoachRecord) {
        self.init(years: record.years, yearsSlot: GenericSlot.years.rawValue,
                  qualities: record.profile?.qualities ?? [], aboutThem: record.profile?.aboutThem)
    }
}

extension ProfileRecord {
    /// What a finished session says for a profile, in the words of the CV: the qualities, each with the option it was,
    /// and how the person described themselves.
    init(_ result: CoachResult) {
        let qualities = result.qualities.map { pick in
            let token: String? = if case .option(.quality(let token), _) = pick { token } else { nil }
            return ProfileAnswers.Quality(label: pick.text, token: token)
        }
        self.init(qualities: qualities, aboutThem: result.answers.goals.first, declined: nil)
    }
}
