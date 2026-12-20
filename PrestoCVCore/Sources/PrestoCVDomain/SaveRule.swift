import Foundation

/// "Has enough content to be saved", the one definition (R6). A CV can be saved once a detail of its person is written,
/// or one of its sections has an entry, even one the person has only just added. The CV's own title, which only names it
/// in the list, does not count.
///
/// It reads plain values, so that a CV kept in another shape, such as the app's stored CVs before the migration, is
/// judged by the same rule.
public enum SaveRule {
    /// - Parameters:
    ///   - personalDetails: The text of each detail of the person. White space does not count.
    ///   - sectionSizes: How many entries each section has.
    public static func allowsSaving(personalDetails: [String], sectionSizes: [Int]) -> Bool {
        personalDetails.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } || sectionSizes.contains { $0 > 0 }
    }
}

/// Whether a CV can be saved, and if not, why (R6, R7).
public enum SaveVerdict: Hashable, Sendable {
    case ok
    /// Nothing is written yet, by `SaveRule`.
    case notEnoughContent
    /// A text is above `CVLimits.maxTextBytes` or `CVLimits.maxTextCharacters`.
    case textTooLong(CVTextField)
    /// A section has more than `CVLimits.maxEntriesPerSection` entries.
    case tooManyEntries(CVSection)
    /// All the texts together are above `CVLimits.maxTotalTextBytes`; or the texts and lists of the draft (the texts
    /// not placed, the coach's lines), or the projects and their technologies, are above the limits of one text or of
    /// one section (`CVLimits`): the draft is not printed, and no screen shows the projects yet (#851), so no field is
    /// named for them.
    case cvTooLarge
}

extension CV {
    /// The save rule and the size limits, in this order: enough content, each text, each section, the projects, the
    /// draft's texts and lists, the whole CV. The first that fails is the reason. Text is never cut to fit. The draft
    /// is not content: it never makes a CV savable, but every text and list it stores counts in the limits
    /// (`DraftBlock.storedTexts`, `storedCounts`), the same ones the store's reader caps, so a draft saved within them
    /// always reads back. A project is content, as an entry of any section is.
    public func saveCheck() -> SaveVerdict {
        guard hasEnoughContent else { return .notEnoughContent }
        let p = personal, s = sections
        var texts: [(field: CVTextField, text: String)] = [
            (.title, title), (.fullName, p.fullName), (.professionalTitle, p.professionalTitle), (.location, p.location), (.summary, p.summary),
        ]
        texts += s.experiences.flatMap { [(CVTextField.experienceRole, $0.role), (.experienceCompany, $0.company),
                                          (.experienceLocation, $0.location), (.experienceDescription, $0.description)] }
        texts += s.education.flatMap { [(CVTextField.educationDegree, $0.degree), (.educationSchool, $0.school), (.educationDescription, $0.description)] }
        texts += s.skills.map { (CVTextField.skillName, $0.name) }
        texts += s.languages.map { (CVTextField.language, $0.language) }
        texts += s.certifications.flatMap { [(CVTextField.certificationName, $0.name), (.certificationIssuer, $0.issuer),
                                             (.certificationDescription, $0.description)] }
        texts += s.profiles.map { (CVTextField.profilePlatform, $0.platform) }
        texts += s.interests.map { (CVTextField.interest, $0) }
        for (field, text) in texts where !CVLimits.fits(text) {
            return .textTooLong(field)
        }
        let sizes: [(CVSection, Int)] = [(.experiences, s.experiences.count), (.education, s.education.count), (.skills, s.skills.count),
                                         (.languages, s.languages.count), (.certifications, s.certifications.count),
                                         (.profiles, s.profiles.count), (.interests, s.interests.count)]
        if let (section, _) = sizes.first(where: { $0.1 > CVLimits.maxEntriesPerSection }) { return .tooManyEntries(section) }
        // No screen shows the projects yet, so a limit they pass names no field (#851)
        let projectTexts = s.projects.flatMap { [$0.name, $0.description] + $0.technologies }
        if s.projects.count > CVLimits.maxEntriesPerSection || !projectTexts.allSatisfy(CVLimits.fits)
            || s.projects.contains(where: { $0.technologies.count > CVLimits.maxEntriesPerSection }) {
            return .cvTooLarge
        }
        // Each list of the draft counts as a section, each of its texts as a text of the CV
        let draftTexts = draft?.storedTexts ?? [], draftCounts = draft?.storedCounts ?? []
        if draftCounts.contains { $0 > CVLimits.maxEntriesPerSection } || !draftTexts.allSatisfy(CVLimits.fits) {
            return .cvTooLarge
        }
        // The addresses and the language tag count too: they are printed. Each has its own bound, so no field is named for them.
        // The texts of the projects and of the draft count as well: they are stored with the CV.
        let others = [p.email?.value, p.phone?.value, p.website?.value, language?.tag].compactMap { $0 }
            + s.certifications.compactMap { $0.link?.value } + s.profiles.map { $0.link.value }
            + projectTexts + s.projects.compactMap { $0.link?.value } + draftTexts
        let total = texts.reduce(0) { $0 + $1.text.utf8.count } + others.reduce(0) { $0 + $1.utf8.count }
        return total > CVLimits.maxTotalTextBytes ? .cvTooLarge : .ok
    }
}
