/// The lasting identity of an entry of a CV: a job, a study, a skill, a language, a certification, a profile or a
/// project. It stays with the entry through every edit of its values, a move, a save and a load, so what the CV keeps
/// about an entry (the marks of its draft) follows the entry and never lands on another one (ADR 0045). It is a number
/// the CV gives, unique among the entries the CV holds; it means nothing outside its CV, and it is never printed.
///
/// An interest has none: it is one text, and the list keeps no two equal, so its text already tells it apart.
public struct EntryID: Hashable, Sendable {
    /// The largest number an id can have, as the stored file bounds it.
    public static let maxNumber = Int(Int32.max)

    public let number: Int

    /// Nil for a number outside 1 to `maxNumber`.
    public init?(_ number: Int) {
        guard (1...Self.maxNumber).contains(number) else { return nil }
        self.number = number
    }

    /// The id with the number in 1 to `maxNumber` nearest to `number`, for a number `EntryIDs` already bounded.
    fileprivate init(clamping number: Int) {
        self.number = min(max(number, 1), Self.maxNumber)
    }
}

/// Gives the ids of new entries: never one it has seen, given or not. The CV numbers its new entries with it, and an
/// editor that makes rows before the CV sees them takes theirs from one that has seen every id of the CV it stands on.
public struct EntryIDs: Sendable {
    private var seen = Set<Int>()
    private var highest = 0

    public init() {}

    /// A maker that has seen every id of `sections`.
    init(above sections: CVSections) {
        see(sections)
    }

    /// Notes `id`, so it is never given.
    public mutating func see(_ id: EntryID?) {
        guard let id else { return }
        seen.insert(id.number)
        highest = max(highest, id.number)
    }

    /// Notes every id of `sections`, the projects' included.
    public mutating func see(_ sections: CVSections) {
        sections.forEachEntry { see($0.id) }
    }

    /// A new id: one above the highest it has seen or, once that is the largest number, the lowest it has not seen. One
    /// is always free: a CV holds far fewer entries (`CVLimits`), and an editor makes far fewer rows; were every number
    /// seen, it would give the largest again (R9 allows no trap).
    public mutating func make() -> EntryID {
        let number = highest < EntryID.maxNumber ? highest + 1 : (1...EntryID.maxNumber).first { !seen.contains($0) }
        let id = EntryID(clamping: number ?? EntryID.maxNumber)
        see(id)
        return id
    }
}

// MARK: - Entries with an id

/// An entry of a section that has an id: nil until a CV gives it one.
package protocol IdentifiedEntry {
    var id: EntryID? { get set }
}

extension Experience: IdentifiedEntry {}
extension Education: IdentifiedEntry {}
extension Skill: IdentifiedEntry {}
extension LanguageSkill: IdentifiedEntry {}
extension Certification: IdentifiedEntry {}
extension ProfileLink: IdentifiedEntry {}
extension Project: IdentifiedEntry {}

extension CVSections {
    /// The ids of the entries of `section`, in its order; none for the interests, which have no ids. The projects are
    /// no `CVSection` yet: no mark of the draft can name one (`EntryField`).
    package func ids(of section: CVSection) -> [EntryID?] {
        switch section {
        case .experiences: experiences.map(\.id)
        case .education: education.map(\.id)
        case .skills: skills.map(\.id)
        case .languages: languages.map(\.id)
        case .certifications: certifications.map(\.id)
        case .profiles: profiles.map(\.id)
        case .interests: []
        }
    }

    /// Calls `body` with every entry that has an id, section by section in the order of `CVSection`, then the projects.
    func forEachEntry(_ body: (any IdentifiedEntry) -> Void) {
        experiences.forEach(body); education.forEach(body); skills.forEach(body)
        languages.forEach(body); certifications.forEach(body); profiles.forEach(body); projects.forEach(body)
    }

    /// The same sections, each entry with an id no other entry has: an entry keeps its id unless an entry before it
    /// already has it, and an entry with none, or with one taken before it (a copy), gets a new one that no entry of
    /// `old` or of these sections has. The order is that of `CVSection`, then the projects, and that of each section:
    /// a CV without projects is numbered as it was before they joined it (#851).
    func numbered(after old: CVSections) -> CVSections {
        var ids = EntryIDs(above: old)
        ids.see(self)
        var held = Set<EntryID>()
        func number<Entry: IdentifiedEntry>(_ entries: inout [Entry]) {
            for index in entries.indices {
                if let id = entries[index].id, held.insert(id).inserted { continue }
                let id = ids.make()
                entries[index].id = id
                held.insert(id)
            }
        }
        var result = self
        number(&result.experiences); number(&result.education); number(&result.skills)
        number(&result.languages); number(&result.certifications); number(&result.profiles); number(&result.projects)
        return result
    }
}
