import Testing
import TradeCVs

/// The bell polisher with three workplaces, at two of which the market names the job otherwise: at a foundry a
/// finisher of castings, with a name for a man and one for a woman, and at a museum a restoration assistant, one name
/// for both. The parish keeps the trade's name.
enum RoleNameSample {
    static let foundry = RoleName(
        shown: "Rifinitore/rifinitrice di getti",
        gendered: GenderedName(masculine: "Rifinitore di getti", feminine: "Rifinitrice di getti"))
    static let museum = RoleName(shown: "Assistente di restauro")

    /// The Italian bell polisher with a museum among its employer types and the given names of the job.
    static func cv(roleNames: [String: RoleName]) -> TradeCV {
        let italian = TradeFixtures.italian
        let vocabulary = italian.vocabulary
        return TradeCV(
            trade: italian.trade, market: italian.market, language: italian.language, names: italian.names,
            roleNames: roleNames,
            vocabulary: Vocabulary(
                slots: vocabulary.slots, flags: vocabulary.flags, roles: vocabulary.roles,
                employerTypes: ["parrocchia", "fonderia", "museo"], acronyms: vocabulary.acronyms),
            summary: italian.summary, roles: italian.roles, skills: italian.skills, norms: italian.norms,
            provenance: italian.provenance)
    }

    static let named = cv(roleNames: ["fonderia": foundry, "museo": museum])
    static let unnamed = cv(roleNames: [:])
}

/// The gender and the workplaces a person gave, and the name of their job.
struct RoleRow: Sendable, CustomTestStringConvertible {
    let name: String
    let gender: Gender?
    let employerTypes: Set<String>
    let role: String

    var testDescription: String { name }

    init(_ name: String, _ gender: Gender?, _ employerTypes: Set<String>, role: String) {
        self.name = name
        self.gender = gender
        self.employerTypes = employerTypes
        self.role = role
    }

    static let masculine = "Lucidatore di campane"
    static let feminine = "Lucidatrice di campane"
    static let shown = "Lucidatore/lucidatrice di campane"

    static let rows: [RoleRow] = [
        // No workplace: the trade's name, as before
        RoleRow("no workplace, masculine: the trade's name", .masculine, [], role: masculine),
        RoleRow("no workplace, feminine: the trade's name", .feminine, [], role: feminine),
        RoleRow("no workplace, no gender: the trade's shown name", nil, [], role: shown),
        // One workplace the trade names the job at
        RoleRow("a foundry, masculine: its name for a man", .masculine, ["fonderia"], role: "Rifinitore di getti"),
        RoleRow("a foundry, feminine: its name for a woman", .feminine, ["fonderia"], role: "Rifinitrice di getti"),
        RoleRow("a foundry, no gender: its shown name", nil, ["fonderia"], role: "Rifinitore/rifinitrice di getti"),
        RoleRow("a museum, whose job's name has no gender", .masculine, ["museo"], role: "Assistente di restauro"),
        RoleRow("a museum, feminine", .feminine, ["museo"], role: "Assistente di restauro"),
        RoleRow("a museum, no gender", nil, ["museo"], role: "Assistente di restauro"),
        // One workplace the trade names nothing at
        RoleRow("a parish, named nothing by the trade: the trade's name", .feminine, ["parrocchia"], role: feminine),
        RoleRow("a parish, no gender: the trade's shown name", nil, ["parrocchia"], role: shown),
        // Several workplaces: one job lists the duties of all of them
        RoleRow("a foundry and a museum, both named: the trade's name", .masculine, ["fonderia", "museo"],
                role: masculine),
        RoleRow("a foundry and a parish: the trade's name", .feminine, ["fonderia", "parrocchia"], role: feminine),
        RoleRow(
            "a foundry and a workplace outside the form, still two workplaces: the trade's name", nil,
            ["fonderia", "cantiere"], role: shown),
    ]
}

@Suite("The name of the job after the person's workplace")
struct RoleNameTests {
    private func filled(_ cv: TradeCV, _ row: RoleRow) -> FilledCV {
        fill(
            cv,
            answers: TradeFixtures.answers(gender: row.gender, band: .experienced, employerTypes: row.employerTypes),
            seed: "persona-1", gaps: .kept)
    }

    @Test("The job takes the name the trade gives the one workplace the person gave in their gender, else the trade's",
          arguments: RoleRow.rows)
    func role(row: RoleRow) {
        let filled = filled(RoleNameSample.named, row)

        #expect(filled.role == row.role)
        #expect(
            filled.title == RoleNameSample.named.names.title(for: row.gender),
            "the title is the trade and its qualification, whatever the workplace")
    }

    @Test("A trade that names nothing per workplace names every job as the trade, whatever the workplace",
          arguments: RoleRow.rows)
    func noMap(row: RoleRow) {
        let filled = filled(RoleNameSample.unnamed, row)

        #expect(filled.role == RoleNameSample.unnamed.names.title(for: row.gender))
        #expect(filled.title == filled.role)
    }

    @Test("The names of the job change only the job's name: the title, lines and norms stay as without them",
          arguments: RoleRow.rows)
    func onlyTheRole(row: RoleRow) {
        let named = filled(RoleNameSample.named, row)
        let unnamed = filled(RoleNameSample.unnamed, row)

        #expect(FilledCV(
            trade: named.trade, market: named.market, title: named.title, role: unnamed.role, summary: named.summary,
            roles: named.roles, skills: named.skills, norms: named.norms, goals: named.goals,
            qualities: named.qualities, anotherTrade: named.anotherTrade) == unnamed)
    }

    @Test("A name of the job at an employer type the vocabulary does not declare is never used, unchecked CV or not")
    func undeclaredEmployerType() {
        let cv = RoleNameSample.cv(roleNames: ["cantiere": RoleNameSample.museum])
        let filled = fill(
            cv, answers: TradeFixtures.answers(gender: .feminine, employerTypes: ["cantiere"]), seed: "persona-1",
            gaps: .kept)

        #expect(filled.role == RoleRow.feminine, "a workplace outside the form keeps the trade's name for the job")
    }

    @Test("A person of another trade gets no job name from the trade's names of the job")
    func anotherTrade() {
        let filled = fill(
            RoleNameSample.named, answers: TradeFixtures.answers(trade: "altro mestiere", employerTypes: ["fonderia"]),
            seed: "persona-1", gaps: .kept)

        #expect(filled.title == nil && filled.role == nil, "neither the trade's name nor the workplace's is theirs")
    }
}
