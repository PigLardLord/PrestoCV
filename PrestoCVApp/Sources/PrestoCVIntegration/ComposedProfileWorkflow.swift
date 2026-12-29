import CVDrafting
import PrestoCVDomain
import PrestoCVWorkflowPorts
import TradeCVs
import TradeCoach

/// Composes the profile of a CV from what its person told the coach (#993), with no model and no network.
public struct ComposedProfileWorkflow: ProfileComposing {
    private let answers: ProfileAnswers
    private let market: Market
    private let texts: any ProfileTextsReading

    /// - Parameters:
    ///   - market: The market of the coach's session: the language of a CV that says none, and the variety of one that
    ///     names only its language, such as the Portuguese of Portugal.
    public init(answers: ProfileAnswers, market: Market, texts: any ProfileTextsReading) {
        self.answers = answers
        self.market = market
        self.texts = texts
    }

    @concurrent public func composer(for cv: CV) async -> ProfileComposer {
        // A text cut off is found by the rule of the corrections (`OwnTextCorrectionWorkflow`): there is one
        let language = CorrectionLanguage(of: cv.language, in: market)
        return ProfileComposer(answers: answers, texts: await texts.texts(for: tag(of: cv))) { text in
            language.map { CutOffText.isCutOff(text, in: $0) } ?? false
        }
    }

    private func tag(of cv: CV) -> String {
        guard let language = cv.language?.tag else { return market.rawValue }
        return market.rawValue.hasPrefix(language + "-") ? market.rawValue : language
    }
}

extension ProfileAnswers {
    /// What the answers of a coach's session say for a profile: the years in the trade, the qualities, each with the
    /// option it was, and how the person described themselves.
    public init(_ answers: [QuestionID: Answer]) {
        let years: Int? = if case .text(let digits) = answers[.years] { Int(digits) } else { nil }
        let picks: [Pick] = if case .picks(let picks) = answers[.qualities] { picks } else { [] }
        let aboutThem: String? = if case .text(let words) = answers[.goals] { words } else { nil }
        let qualities = picks.map { pick in
            let token: String? = if case .option(.quality(let token), _) = pick { token } else { nil }
            return Quality(label: pick.text, token: token)
        }
        self.init(years: years, yearsSlot: GenericSlot.years.rawValue, qualities: qualities, aboutThem: aboutThem)
    }
}
