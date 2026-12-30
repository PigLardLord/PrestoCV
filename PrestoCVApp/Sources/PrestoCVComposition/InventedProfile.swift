#if DEBUG
import CVDrafting
import PrestoCVDomain
import PrestoCVWorkflowPorts
import Synchronization

/// Invented answers to the coach, in Italian, in place of those kept beside a CV, for the tests of the proposed profile
/// (#993): the rules that compose it are the app's own, so a quality counts on a CV that has its label among the
/// skills, and `aboutThem` on one whose profile says it. They hold no one's data. They exist in Debug builds only
/// (`ReleaseHygieneTests`) and are chosen by the composition from a launch argument (`LaunchFixtures`).
final class InventedProfile: ProfileComposing {
    static let aboutThem = "Sono preciso, puntuale e mi piace lavorare in squadra."
    /// What was decided on each CV's proposals, while the app is open: nothing is written.
    private let choices = Mutex<[CVID: ProfileChoice]>([:])

    @concurrent func composer(for cv: CV) async -> ProfileComposer? {
        ProfileComposer(
            answers: ProfileAnswers(
                years: 5, yearsSlot: "years",
                qualities: [.init(label: "Affidabilità", token: "reliability"),
                            .init(label: "Precisione", token: "precision")],
                aboutThem: Self.aboutThem),
            choice: choices.withLock { $0[cv.id] } ?? .none,
            texts: ProfileTexts(
                oneYear: "{years} anno di esperienza.", years: "{years} anni di esperienza.",
                yearWords: ["anno", "anni"], ageBefore: ["ho"], ageAfter: [],
                qualities: ["reliability": "affidabilità", "precision": "attenzione ai dettagli"], and: "e"),
            isCutOff: { CutOffText.isCutOff($0, in: .italian) })
    }

    @concurrent func keep(_ choice: ProfileChoice, for cv: CVID) async throws(CoachRecordFailure) {
        choices.withLock { $0[cv] = choice }
    }
}
#endif
