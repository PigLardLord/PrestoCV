// MARK: - The keys of the questions' words in the app's catalog

/// The key in the app's string catalog of each question and option (coach analysis 3): the questions hold no words, and
/// only the view turns a key into text (R13). A token of a trade gets its key from its name, so a token shared by
/// several trades, such as `driving-licence`, has one key, and a new token needs new keys before its trade ships.
public enum CatalogKey {
    /// The key of a question's words: `coach.question.<id>` for a generic question, `coach.role.<token>`,
    /// `coach.flag.<token>` and `coach.slot.<token>` for the trade's own. Every earlier job shares the keys of its fields,
    /// every language its level's, and the role's question reads otherwise with no trade ("Che lavoro fai?").
    public static func question(_ question: Question) -> String {
        switch question.id {
        case .role(let token): "coach.role." + token
        case .flag(let token): "coach.flag." + token
        case .slot(let token): "coach.slot." + token
        case .roleForm: question.kind == .open ? "coach.question.ownTrade" : "coach.question.roleForm"
        case .earlierJob(_, let field): "coach.question.earlierJob." + field.rawValue
        case .anotherJob: "coach.question.anotherJob"
        case .languageLevel: "coach.question.languageLevel"
        case .roleWithout: "coach.question.roleWithout"
        case .name: "coach.question.name"
        case .years: "coach.question.years"
        case .employer: "coach.question.employer"
        case .jobCity: "coach.question.jobCity"
        case .startYear: "coach.question.startYear"
        case .stillThere: "coach.question.stillThere"
        case .endYear: "coach.question.endYear"
        case .jobTasks: "coach.question.jobTasks"
        case .jobTools: "coach.question.jobTools"
        case .jobResult: "coach.question.jobResult"
        case .employerType: "coach.question.employerType"
        case .earlierJobs: "coach.question.earlierJobs"
        case .degree: "coach.question.degree"
        case .school: "coach.question.school"
        case .studyYear: "coach.question.studyYear"
        case .languages: "coach.question.languages"
        case .qualities: "coach.question.qualities"
        case .goals: "coach.question.goals"
        case .gender: "coach.question.gender"
        case .phone: "coach.question.phone"
        case .email: "coach.question.email"
        case .homeCity: "coach.question.homeCity"
        }
    }

    /// The key of an option's words, or nil for a trade's name, which the view shows in the form's own words.
    public static func option(_ choice: Choice) -> String? {
        switch choice {
        case .roleName: nil
        case .employerType(let token): "coach.employer." + token
        case .anotherPlace: "coach.option.anotherPlace"
        case .language(let code): "coach.language." + code
        case .level(let level): "coach.level." + level.rawValue
        case .quality(let token): "coach.quality." + token
        case .gender(let gender): "coach.gender." + gender.rawValue
        }
    }
}
