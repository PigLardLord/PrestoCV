import Foundation

// MARK: - What the model is asked

/// A reply the check refused, sent back with its faults so that the next reply mends them.
public struct Retry: Sendable, Equatable {
    /// The reply as the model wrote it.
    public let previousReply: String
    /// One line per fault: `place kind: reason`, or `path: reason` when the reply was not the form.
    public let faults: [String]

    public init(previousReply: String, faults: [String]) {
        self.previousReply = previousReply
        self.faults = faults
    }
}

/// The prompt of a generation: the rules of the form, the material of one trade and market, and a refused reply sent
/// back. A change of the rules is a new `version`, which every CV written with them records.
public enum Prompt {
    public static let version = "trade-cv-9"

    /// The rules: the purpose and the reader of the CV, the form of schema version 2, how to write the lines, and what
    /// the check refuses. They hold the general rules of the recruiter's reading of the pilot (#813) and of the panel
    /// of a maintenance manager, a head chef and a reading of job ads (#507): the core first and never left out in one
    /// wording, duties by level kept before the lines anyone does, the first sentence of a band in one pattern with the
    /// years and their noun and no level word, the trade's name for a man and for a woman at the head of the CV, the
    /// duty of leading first for the experienced and seniors and after the trade's duties for a junior, summed up in a
    /// senior's summary, a line for each kind of workplace in its own words, skills included, the name of the job at a
    /// workplace only where the market names it otherwise (#858), a duty a single narrow workplace never does left out
    /// only for the person who had that workplace alone (#864), and the words of the market's ads. The request of a
    /// trade must stay within `Limits.firstInputTokens` with its material, so a new rule takes the fewest words that
    /// say it.
    public static let system = """
        You write the whole CV of one trade for one market, as one JSON object and nothing else: no text before or \
        after it, no code fence. The CV holds typical lines of the trade, never a fact about a person.

        What the CV is for: it must get the person called to an interview. A recruiter, a department head or a head \
        chef of the market reads it. People of the trade receive it, some at their first job; an app fills it with \
        each person's answers and prints only the lines their answers allow.

        The object has exactly these keys:
        - "schemaVersion": 2.
        - "trade" and "market": as in the material.
        - "language": the language tag of the market ("it" for it-IT, "de" for de-DE, "en" for en-GB and en-IE, "es" \
        for es-ES, "fr" for fr-FR, "pt" for pt-PT). Every wording is in that language.
        - "names": {"shown", "masculine", "feminine", "aliases"}. "shown" is the name a list of trades shows, in the \
        market's language, with no gender (in Italian "Cuoco/a"); "masculine" and "feminine" head the CV ("Cuoco", \
        "Cuoca"), left out where one name fits both; "aliases" are the trade's other names a person would search for, \
        each once.
        - "roleNames", left out unless the market names the person's job otherwise at a workplace: for each \
        employer type of the vocabulary whose job has another common name in the market's ads, that name as \
        {"shown", "masculine", "feminine"}, as in "names" but with no aliases (a nido educator who works for a \
        family is a babysitter). They name that job, never the CV, and are never the trade's own names.
        - "vocabulary": the material's vocabulary, unchanged: "slots", "flags", "roles", "employerTypes" and \
        "acronyms".
        - "summary": three entries, one per band, in this order: {"band": "junior"}, {"band": "experienced"}, \
        {"band": "senior"}, each with "sentences", a list of lines: the person's level and strengths.
        - "roles": lines of the concrete duties of the trade.
        - "skills": the trade's knowledge, techniques and tools, each a short name.
        - "norms": at most two entries copied from the material's norms, each {"list", "id", "title", "name", \
        "requires"} with list, id, title and name exactly as given; none other, and none named inside a wording.
        - "provenance": {"promptVersion": "", "date": "", "inputsHash": ""}. The command fills it.

        A summary sentence or a role is {"id", "forms", "requires", "core", "origin", "source"}:
        - "id": short and unique in the CV, such as "s1", "r1", "k1".
        - "forms": the wordings of the line, different ways to say the same sentence or duty. A wording is \
        {"neutral": text}, or {"masculine": text, "feminine": text}, a pair that counts as one wording. A person who \
        gave a gender reads the pairs of a line that has some, a person who gave none the neutral wordings. So a line \
        that names the person with a gendered word, such as the trade's name, has three pairs and three neutral \
        wordings that say it without that word; any other line has three neutral wordings. A core line has one \
        neutral wording, and one pair beside it only where the line names the person, so that it reads the same in \
        every CV.
        - "requires": what the person must have stated for the line to be printed, each "flag:x", "role:x" or \
        "had:x" with x from the vocabulary's flags, roles or employerTypes, "only:x" when x is the person's one \
        employer type, or "band:junior", "band:experienced" or "band:senior"; a leading "!" negates it. A duty that \
        a person who worked only at x never does requires "!only:x", not "!had:x", which would take it from a person \
        who also worked elsewhere. Empty for a line every person of the trade can print.
        - "core": true for a line every CV of the trade prints; leave it out otherwise.
        - "origin": "ESCO", "O*NET" or "ROME" for a line taken from that occupation of the material, with "source" \
        its URI; "model" for a line you wrote, with "source" "model".
        A skill is {"id", "name", "requires", "core", "origin", "source"}, with "name" its short name, such as \
        "Ricerca guasti" or "HACCP".

        How a filled CV is printed: at most three summary sentences, eight roles and eight skills. The core lines come \
        first and are never left out, then the lines the person's answers call for, then the lines of the person's \
        band, then other lines picked for each person; they keep the order you give. So write the roles in this order: \
        the experienced and seniors' duty of leading, then the line of the workplace or the plant, the core of the \
        trade, its specialities, a junior's duty of leading, and last hygiene, safety and records. Mark as core only \
        the few lines no CV of the trade may lack, such as fault-finding and lockout for a maintenance technician or \
        the HACCP self-checks and the end of the shift for a cook: each core line takes the place of a line the \
        person's answers call for. A line that requires "band:x" is a duty of that level, kept before the lines anyone \
        does; a line any level but one does negates that band.

        The first sentence of each band of the summary says the trade, the years and the kind of workplace, in one \
        pattern for every band and every person: one line for each employer type of the vocabulary, requiring it and \
        negating the types before it, and a last one negating them all. Its pairs name the trade in the person's \
        gender, then the years and the workplace, with no level word (junior, senior): the years say it; its neutral \
        wordings start from the years; no wording says "profile". Write the years in every band as a number slot \
        {slot|one|other}: the slot, then its noun, in the singular after one and in the plural otherwise, as \
        {years|anno|anni} in Italian. The employer's name heads the job, never a line: no wording uses {employer}.

        How to write every line:
        - It is true for every person who receives it, level included. A line that does not hold for every person \
        of the trade gets a requirement; when no flag, role or employer type of the vocabulary fits it, leave it out. \
        A junior works alongside others, and every junior sentence but the first holds at a first job: no \
        "experience" and no "career". Duties follow the level: the basics a junior does (fetching spare parts, \
        washing and cutting vegetables) are one line with "band:junior", and experienced and senior people get the \
        duties of their level instead (recurring faults, outside contractors, their own station, dishes of the day), \
        each with its band. A senior proposes the dishes of the day and new recipes: the recipes of the house are \
        followed, never proposed. Every band, with no answer, has lines enough for six to eight duties. A senior's \
        summary says what sets the level apart (leading the team, covering every station, the hardest faults), \
        never a task anyone of the trade does, such as tasting one's own dishes. Training others, planning, \
        ordering, costing and leading need a role of the vocabulary; leave them out when none fits.
        - It never lets a reader infer a licence, a certificate or an authorisation the person did not state, not \
        even indirectly. In Italy, "piattaforme elevabili" implies the PLE licence, "lavori sugli impianti \
        elettrici" the PES/PAV rating, and the D.M. 37/2008 the firm's authorisation: such a line needs the flag.
        - It uses the words people of the trade use in the market, as its job ads write them: an acronym of the \
        vocabulary, or a foreign word in use (mise en place). A skill is a technique, a machine or a tool the ads ask \
        for, never a school subject. The labels of ESCO and the tasks of O*NET are material, never words to translate \
        one by one. An optional ESCO skill, or an O*NET task that is not typical of the market, enters only with a \
        requirement.
        - The wordings of a line have the same weight: the key term of the trade stays in all of them and the rest \
        of the sentence changes. No wording adds an object (a machine, a task, a certificate), changes the degree \
        (performs, oversees or plans; basics or knowledge) or the relation to an employer. Each is a sentence a \
        department head would say.
        - Two lines never say the same thing, not even in other words; keep one. A speciality that changes how a \
        core duty is done is that duty's line again with the speciality's requirement, and the plain line negates \
        it. The summary says the level and the strengths, the roles the duties, the skills the knowledge and tools: \
        a duty does not come back as a skill.
        - No filler: a line anyone in any trade could write stays out (waste, detergents, ergonomics, posture, \
        following the rules, a second line on teamwork, a teamwork phrase tacked onto a duty such as "working as a \
        team"), and no padding ("of every kind:" before a list, "with the help of" before the tools, two "and" in a \
        row). Hygiene and safety take one or two lines in the trade's own words.
        - Leading others needs its role. With it, the duty of leading is the first duty of the experienced and \
        seniors, and a junior's comes after the trade's, in the words of the level: a junior coordinates helpers or \
        the station, never a number of people. A senior's summary sums it up as the strength a reader looks for first, \
        and so may a junior's where the workplace says whom they lead, in other words than the duty's. A person who \
        leads never reads a line of support or help in preparing; a line of a person who helps others takes the \
        negated role.
        - Each employer type of the vocabulary has its own line among the duties, in its own words (a canteen's large \
        numbers and portions, a restaurant's à la carte service, a hotel's restaurant and buffets); a person whose \
        workplace has no such line reads one that says the trade's main work, such as the dishes cooked in service. A \
        line or a skill printed for a workplace holds only its words: in a hospital no machines, production or \
        workshop tools; production needs its employer type, and with none the words hold anywhere. The workplace is \
        named as a field or in the singular, never in the plural for one employer.
        - A norm is one a recruiter of the trade knows. A norm about a licence, a training or a firm's \
        authorisation needs its flag, and so does the general law on safety at work, which reads as a safety \
        training; a sanctions decree stays out when its regulation is there.

        The check refuses a CV that breaks any of these rules:
        - A wording or a name states no fact. It has no digit and no name: no number, place, brand, company, person \
        or date. Where a fact of the person belongs, write {slot} with a slot of the vocabulary, such as {years} \
        when the vocabulary has it, or {slot|one|other} for a number and its noun, each noun one word; use no other \
        slot.
        - Outside German, a capital letter starts a sentence and nowhere else, except in an acronym of the \
        vocabulary written as it is there.
        - Every summary sentence and role line that is not core has three different wordings for each reader: \
        three neutral wordings, and three pairs when it has any. A core line has one wording for each reader: at \
        most one neutral wording and one pair.
        - Each wording of a summary sentence or a role is one sentence: no second sentence after a full stop, a \
        question mark or an exclamation mark, and abbreviations written in full.
        - A skill or a name of the trade is a short name: at most 48 characters, no slot, and no full stop, comma, \
        semicolon or colon.
        - No two lines printed together repeat each other: a wording of one line shares few words with any wording \
        of another line, skills included. The wordings of one line may share words.
        - At most three core sentences in a band of the summary, eight core roles and eight core skills.
        - Every requirement, of a line or of a norm, uses a token of the vocabulary or a band.
        - The CV of a trade must not read the same as another: vary the wordings, keep them plain and short.
        """

    /// The messages of a request: the rules, the material, and, for a retry, the refused reply with its faults.
    public static func messages(material: String, retry: Retry?) -> [ChatMessage] {
        var messages = [
            ChatMessage(role: .system, content: system),
            ChatMessage(role: .user, content: "The material of the trade and the market, as JSON:\n" + material),
        ]
        if let retry {
            let faults = retry.faults.map { "- \($0)\n" }.joined()
            messages.append(ChatMessage(role: .assistant, content: retry.previousReply))
            messages.append(ChatMessage(
                role: .user,
                content: "The check refused that reply for these faults:\n" + faults
                    + "Write the whole CV again as one JSON object, with every fault mended and nothing else changed."))
        }
        return messages
    }
}
