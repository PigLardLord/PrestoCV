import Testing
import Foundation

// MARK: - The look lives in one folder

/// A screen writes no look value: no font, hue, look number, animation, surface, control style, read of the text size or
/// limit on text. It names a role or a component of `PrestoCVNext/DesignSystem`, and the folder writes each kind of value
/// only in the home file of its kind (ADR 0044, docs/design/design-system.md). Every line that may stay is an entry of
/// one of two files: the permanent exceptions, each with its kind and its reason, and the pending ones, each with the
/// issue that will remove it, which may only shrink.
///
/// The checks read the skeleton of the files git tracks (`SwiftCode`): comments and the text of strings do not count.
@Suite("The look - no look value outside the design system")
struct LookValuesTests {

    /// The six kinds of a permanent exception, as ADR 0044 (decision 8) lists them
    static let kinds = ["sample", "shim", "fact", "systemAnimation", "behaviour", "standIn"]
    /// The families that read how a screen is built: a permanent entry there is a behaviour or a stand-in only
    static let structuralFamilies = ["textSize", "tapTarget", "label", "systemControl"]
    static let families = LookFamily.allCases.map(\.rawValue)

    // MARK: - The exception files against the hits

    /// The failures of the comparison of the hits with the entries: a hit with no entry, a count that differs, an entry
    /// that covers nothing. A colour set with no entry is reported by `AssetSymbolClashTests`. The family `tone` counts
    /// cases, not lines: `toneComparison` reads its entries. A hit with no entry of a structural family has a message
    /// of its own (`firstFailure`).
    static func comparison(hits: [LookPair: [Int]], sources: LookSources, permanent: [LookExceptionsFile.Entry],
                           pending: [LookPendingFile.Entry]) -> [String] {
        let rules = LookRules(sources)
        let tone = LookFamily.tone.rawValue
        var listed: [LookPair: Int] = [:]
        var where_: [LookPair: [String]] = [:]
        for entry in permanent where entry.family != tone {
            let pair = LookPair(file: entry.file, family: entry.family)
            listed[pair, default: 0] += entry.hits
            where_[pair, default: []].append(LookExceptionsFile.path)
        }
        for entry in pending where entry.family != tone {
            let pair = LookPair(file: entry.file, family: entry.family)
            listed[pair, default: 0] += entry.hits
            where_[pair, default: []].append(LookPendingFile.path)
        }
        var problems: [String] = []
        for pair in hits.keys.sorted() {
            let lines = hits[pair] ?? []
            guard let count = listed[pair] else {
                guard pair.family != LookFamily.colourSet.rawValue else { continue }
                let file = sources.file(pair.file)
                problems += lines.map {
                    firstFailure(family: pair.family, file: file, path: pair.file, line: $0, rules: rules)
                }
                continue
            }
            if count != lines.count {
                problems.append("The exception files count \(count) `\(pair.family)` hits in `\(pair.file)`; the file has \(lines.count) "
                                + "(lines \(lines.map(String.init).joined(separator: ", "))). An entry covers exactly the hits it counts.")
            }
        }
        for pair in listed.keys.sorted() where hits[pair] == nil {
            let files = Array(Set(where_[pair] ?? [])).sorted().joined(separator: " and ")
            problems.append("`\(pair.file)` has no `\(pair.family)` hit any more: remove its entry from \(files).")
        }
        return problems
    }

    /// The message of a hit that no entry covers. Each structural family has its own; the others share one.
    static func firstFailure(family: String, file: LookSources.File?, path: String, line: Int,
                             rules: LookRules) -> String {
        let shown = file?.sourceLine(line) ?? ""
        let place = "`\(path):\(line)`"
        let chapter = "docs/design/design-system.md, \"Use a component, never build one in a screen\""
        switch family {
        case LookFamily.systemControl.rawValue:
            let hit = file.flatMap { ControlLabels.systemControlHits(in: $0.skeleton).first { $0.line == line } }
            if let hit, hit.isDeclaration {
                return "\(place): `\(hit.name)` is declared in a screen and has the name of a place where the system "
                    + "draws controls: `\(shown)`. Give it another name: the check reads that word as the system's "
                    + "call."
            }
            return "\(place): `\(hit?.name ?? "")` in a page: `\(shown)`. In a page you write no system control: a "
                + "row, a button, a switch, a menu and a field come from the folder. You write Button only in a bar, a "
                + "menu, a swipe action or a dialog. \(chapter), says which component to take. If none fits, add the "
                + "component, or a case of one, to PrestoCVNext/DesignSystem in this pull request, with this screen as "
                + "its first user. If the control stands in a member that only a bar, a menu, a swipe action or a "
                + "dialog uses: the member must be a computed property or a function, used by its bare name, and its "
                + "name must be the only one of that name in the file."
        case LookFamily.tapTarget.rawValue:
            return "\(place): a tap target built in a screen: `\(shown)`. A row, a button and any piece that takes a "
                + "tap comes from PrestoCVNext/DesignSystem: \(chapter), says which one. If none fits, add the "
                + "component, or a case of one, to the folder in this pull request, with this screen as its first user."
        case LookFamily.label.rawValue:
            let hit = file.flatMap { rules.labelHits(in: $0.skeleton)[line] } ?? .built(control: "")
            return labelFailure(hit, place: place, shown: shown)
        case LookFamily.textSize.rawValue:
            return "\(place): a screen reads the text size, switches a layout by it, or scales a measure by it: "
                + "`\(shown)`. The switch between side by side and stacked, and a measure that grows with the text, "
                + "belong to a component: use SideBySide, NameAndValue, sheetDetents(), Glyph or a row of "
                + "PrestoCVNext/DesignSystem."
        default:
            return "\(place): a `\(family)` value in a screen: `\(shown)`. Use a role or a component of "
                + "PrestoCVNext/DesignSystem (docs/design/design-system.md). If none fits, add one with this line as "
                + "its first user."
        }
    }

    /// The message of a hit of the family `label`, by its reason.
    private static func labelFailure(_ hit: LookRules.LabelHit, place: String, shown: String) -> String {
        switch hit {
        case .views(let control, let count):
            return "\(place): the label of `\(control)` holds `\(count)` views: `\(shown)`. A label is one view: "
                + "words, words with a symbol, or one view of PrestoCVNext/DesignSystem. Two views side by side are a "
                + "row built in a screen: use NameAndValue inside the label of a row of the folder, or add the "
                + "component."
        case .unreadName(let control, let name):
            return "\(place): the label of `\(control)` is `\(name)`, and this file gives `\(name)` no body to read: "
                + "`\(shown)`. A label that comes from a stored property, a parameter or another file cannot be read. "
                + "Write the label as words, or as a computed property or a function of this file. A screen declares "
                + "no wrapper around a row or a button of PrestoCVNext/DesignSystem: take the component itself."
        case .built(let control):
            return "\(place): the label of `\(control)` is built in a screen: `\(shown)`. A label is words (Text, "
                + "WholeWordsText), words with a symbol (Label), or one view of PrestoCVNext/DesignSystem. Use a row "
                + "or a button of the folder (docs/design/design-system.md, \"Use a component, never build one in a "
                + "screen\"), or add one with this screen as its first user."
        }
    }

    /// The failures of the family `tone`: two tones that show the same symbol, beyond what the exception files count
    /// for `Tone.swift`; a count above the cases that share a symbol; an entry of the family for another file.
    static func toneComparison(shared: [LookStructure.SharedSymbol], permanent: [LookExceptionsFile.Entry],
                               pending: [LookPendingFile.Entry]) -> [String] {
        let family = LookFamily.tone.rawValue
        var listed: [String: Int] = [:]
        var listedIn: [String: Set<String>] = [:]
        for entry in permanent where entry.family == family {
            listed[entry.file, default: 0] += entry.hits
            listedIn[entry.file, default: []].insert(LookExceptionsFile.path)
        }
        for entry in pending where entry.family == family {
            listed[entry.file, default: 0] += entry.hits
            listedIn[entry.file, default: []].insert(LookPendingFile.path)
        }
        var problems: [String] = []
        let count = listed[LookRules.tone] ?? 0
        if shared.count > count {
            problems += shared.map { found in
                let roles = found.role == found.earlierRole
                    ? "" : " (the roles `\(found.earlierRole)` and `\(found.role)`)"
                return "`Tone.\(found.earlier)` and `Tone.\(found.tone)` show the same symbol, `\(found.symbol)`"
                    + "\(roles). A tone must not differ from another by colour alone: give it its own symbol, or list "
                    + "it in docs/design/look-pending.json with the issue that will."
            }
        } else if shared.count < count && !shared.isEmpty {
            problems.append("The exception files count \(count) `\(family)` hits in `\(LookRules.tone)`; "
                            + "the file has \(shared.count). An entry covers exactly the hits it counts.")
        }
        for file in listed.keys.sorted() where file != LookRules.tone || shared.isEmpty {
            let files = (listedIn[file] ?? []).sorted().joined(separator: " and ")
            problems.append("`\(file)` has no `\(family)` hit any more: remove its entry from \(files).")
        }
        return problems
    }

    /// The failures of the family `tone` for a `Tone.swift`: a file whose `switch` of `var symbol: Symbol` the check
    /// cannot read, where it would find no two tones alike whatever they show; otherwise each line of that `switch`
    /// that holds something the check does not read (`LookStructure.unreadToneLines(in:)`: the switch is read whole,
    /// in one form), and nothing else; otherwise each case line whose role `systemNames` does not hold
    /// (`LookStructure.unnamedToneRoles(in:systemNames:)`), and nothing else; otherwise those of `toneComparison`, with
    /// each role compared by its system name in `systemNames`.
    static func toneProblems(in file: LookSources.File, systemNames: [String: String],
                             permanent: [LookExceptionsFile.Entry], pending: [LookPendingFile.Entry]) -> [String] {
        guard !LookStructure.toneSymbols(in: file).isEmpty else {
            return ["`\(file.path)` has no `switch` of `var symbol: Symbol` with a case line the check reads "
                    + "(`case .problem: Symbol.alert`), so it cannot tell whether two tones show the same symbol. Keep "
                    + "the symbol of each tone in that switch, or change the check with the file."]
        }
        let unread = LookStructure.unreadToneLines(in: file)
        guard unread.isEmpty else {
            return unread.map { line in
                "`\(file.path):\(line)`: the check cannot read all of this line of the `switch` of "
                    + "`var symbol: Symbol`. It reads case lines of the form `case .problem: Symbol.alert` and nothing "
                    + "else, so it cannot tell which symbol the tones of this switch show. Write each case as "
                    + "`case .<tone>: Symbol.<role>`, or change the check with the file."
            }
        }
        let unnamed = LookStructure.unnamedToneRoles(in: file, systemNames: systemNames)
        guard unnamed.isEmpty, let shared = LookStructure.sharedSymbols(inTones: file, systemNames: systemNames) else {
            return unnamed.map { found in
                "`\(file.path):\(found.line)`: `Symbol.\(found.role)` is not a role that "
                    + "`PrestoCVNext/DesignSystem/Symbols.swift` names with `case .\(found.role): \"<name>\"`, so the "
                    + "check cannot tell which symbol this tone shows. Name a case of `Symbol` on the line, or change "
                    + "the check with the file."
            }
        }
        return toneComparison(shared: shared, permanent: permanent, pending: pending)
    }

    /// The failures of the family `tone` in `sources`: their `Tone.swift`, with each role compared by the system name
    /// their `Symbols.swift` gives it.
    static func toneProblems(in sources: LookSources, permanent: [LookExceptionsFile.Entry],
                             pending: [LookPendingFile.Entry]) throws -> [String] {
        let tone = try #require(sources.file(LookRules.tone), "\(LookRules.tone) is not in the repository")
        let names = LookStructure.systemNames(inSymbols: sources.file(LookRules.symbols))
        return toneProblems(in: tone, systemNames: names, permanent: permanent, pending: pending)
    }

    /// The rules of `exceptionsAreWellFormed` on the two files: a permanent entry has a reason, a decision record that
    /// exists and a kind of the closed list (a behaviour or a stand-in in a structural family); a pending entry has a
    /// positive issue; `families` is the list of the test; every file is one git tracks.
    static func wellFormed(_ exceptions: LookExceptionsFile, _ pending: LookPendingFile, tracked: [String]) -> [String] {
        var problems: [String] = []
        let records = tracked.filter { $0.hasPrefix("docs/architecture/adr/") && $0.hasSuffix(".md") }
        for entry in exceptions.permanent {
            let name = "The permanent exception for `\(entry.file)` (`\(entry.family)`)"
            if (entry.reason ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                problems.append("\(name) gives no reason. A permanent entry says why the line stays.")
            }
            let adr = entry.adr ?? ""
            if adr.isEmpty || !records.contains(where: { $0.hasPrefix("docs/architecture/adr/\(adr)-") }) {
                problems.append("\(name) cites ADR `\(adr)`, which does not exist.")
            }
            let kind = entry.kind ?? ""
            if !kinds.contains(kind) {
                problems.append("\(name) has the kind `\(kind)`. The kinds are: \(kinds.joined(separator: ", ")) (ADR 0044, decision 8). "
                                + "A new kind needs a new decision.")
            } else if structuralFamilies.contains(entry.family) && !["behaviour", "standIn"].contains(kind) {
                problems.append("\(name) has the kind `\(kind)`. A row, a button or a layout that a screen builds is never permanent: "
                                + "in this family only a behaviour that is not a look, or a stand-in of a system sheet, is.")
            }
        }
        for entry in pending.pending where (entry.issue ?? 0) <= 0 {
            problems.append("The pending exception for `\(entry.file)` (`\(entry.family)`) needs the issue that will remove it.")
        }
        if pending.families != families {
            problems.append("docs/design/look-pending.json lists the families \(pending.families); the check knows \(families).")
        }
        let files = Set(tracked)
        let named = exceptions.permanent.map(\.file) + pending.pending.map(\.file)
        for file in Set(named).sorted() where !files.contains(file) && !tracked.contains(where: { $0.hasPrefix(file + "/") }) {
            problems.append("`\(file)` is not in the repository: remove its entry.")
        }
        return problems
    }

    /// The pairs of family and issue whose pending hits grew against the target branch. A pair whose family the target
    /// does not list is free: a new family brings its entries in the pull request that adds it.
    static func growth(here: LookPendingFile, target: LookPendingFile, ref: String) -> [String] {
        func totals(_ file: LookPendingFile) -> [String: [Int: Int]] {
            var totals: [String: [Int: Int]] = [:]
            for entry in file.pending { totals[entry.family, default: [:]][entry.issue ?? 0, default: 0] += entry.hits }
            return totals
        }
        let mine = totals(here)
        let theirs = totals(target)
        var problems: [String] = []
        for family in mine.keys.sorted() where target.families.contains(family) {
            for (issue, hits) in (mine[family] ?? [:]).sorted(by: { $0.key < $1.key }) {
                let before = theirs[family]?[issue] ?? 0
                if hits > before {
                    problems.append("Pending look exceptions grew: `\(family)`, issue #\(issue): \(hits) hits here, \(before) on `\(ref)`. "
                                    + "The pending list may only shrink. Move the value into the design system. A new rule brings "
                                    + "pending entries only in the pull request that adds its family to `families`.")
                }
            }
        }
        return problems
    }

    static func exceptionFiles() throws -> (LookExceptionsFile, LookPendingFile) {
        (try LookExceptionsFile.decode(try Repository.text(LookExceptionsFile.path)),
         try LookPendingFile.decode(try Repository.text(LookPendingFile.path)))
    }

    private static func record(_ problems: [String]) {
        for problem in problems { Issue.record(Comment(rawValue: problem)) }
    }

    // MARK: - Tests on the repository

    @Test("The check reads the screens and the folder of the app, so that a wrong folder does not pass it")
    func checkReadsTheApp() throws {
        let sources = try LookSources.repository()

        #expect(sources.screens.count >= 60, "Only \(sources.screens.count) screens")
        #expect(sources.folderFiles.count >= 20, "Only \(sources.folderFiles.count) files in the folder")
        #expect(sources.file("PrestoCVNext/Features/Export/ExportSheetView.swift") != nil)
        #expect(sources.file(LookRules.typography) != nil)
        #expect(LookRules(sources).roles.contains("lead"))
        #expect(sources.colourSets.contains("PrestoCV/Assets.xcassets/FilledControlFill.colorset"))
    }

    @Test("Every look value outside its home is covered by an entry of an exception file, and every entry counts exactly its hits")
    func screensWriteNoLookValue() throws {
        let sources = try LookSources.repository()
        let (exceptions, pending) = try Self.exceptionFiles()

        Self.record(Self.comparison(hits: LookRules(sources).allHits(), sources: sources, permanent: exceptions.permanent,
                                    pending: pending.pending))
    }

    @Test("A component takes roles and words, never a raw look value")
    func aComponentTakesRoles() throws {
        let sources = try LookSources.repository()
        let views = LookStructure.viewTypes(of: sources)

        Self.record(sources.folderFiles.flatMap { file in
            LookStructure.componentProblems(in: file, viewTypes: views).map { problem in
                "`\(file.path):\(problem.line)`: `\(problem.name)` takes a `\(problem.type)`. A component takes a role (a case, a "
                    + "token), not a value: the caller must not choose the look."
            }
        })
    }

    @Test("No two tones show the same symbol, but for the cases the pending list counts")
    func aToneNeverDiffersByColourAlone() throws {
        let (exceptions, pending) = try Self.exceptionFiles()

        Self.record(try Self.toneProblems(in: LookSources.repository(), permanent: exceptions.permanent,
                                          pending: pending.pending))
    }

    @Test("No type outside the folder is a style, a shape or a layout")
    func noLookTypeOutsideTheFolder() throws {
        Self.record(try LookSources.repository().screens.flatMap { file in
            LookStructure.lookTypes(in: file).map { found in
                "`\(file.path):\(found.line)`: `\(found.type)` conforms to `\(found.protocol)` outside PrestoCVNext/DesignSystem. A "
                    + "style, a shape or a layout is a piece of the look: declare it in the folder."
            }
        })
    }

    @Test("Every type role follows the person's text size")
    func typeFollowsTheTextSize() throws {
        let typography = try #require(try LookSources.repository().file(LookRules.typography))

        Self.record(LookStructure.fixedSizeFonts(in: typography).map { line in
            "`Typography.swift:\(line)`: a font with a fixed size. Build the role on a text style, or give the size a `relativeTo:`."
        } + LookStructure.platformFonts(in: typography).map { line in
            "`Typography.swift:\(line)`: a font built from a platform font. Build the role on a text style."
        })
    }

    @Test("GitHub asks the owner for a review of a change to the permanent list")
    func theOwnerReviewsThePermanentList() throws {
        if !Self.givesThePermanentListAnOwner(try Repository.text(".github/CODEOWNERS")) {
            Issue.record(Comment(rawValue: "`.github/CODEOWNERS` has no line that gives `/docs/design/look-exceptions.json` an owner, "
                + "so GitHub would not ask for a review of a change to the permanent exceptions (ADR 0044, decision 8). Put the line "
                + "back, with its owner."))
        }
    }

    @Test("The line of the permanent list counts outside comments and with an owner", arguments: [
        ("# /docs/design/look-exceptions.json @owner", false),
        ("/docs/design/look-exceptions.json", false),
        ("/docs/design/look-exceptions.json # @owner", false),
        ("/docs/design/look-exceptions.json @owner", true),
    ] as [(String, Bool)])
    func thePermanentListLine(line: String, owned: Bool) throws {
        let real = try Repository.text(".github/CODEOWNERS")
        let without = real.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.hasPrefix("/docs/design/look-exceptions.json") }.joined(separator: "\n")

        #expect(Self.givesThePermanentListAnOwner(real))
        #expect(Self.givesThePermanentListAnOwner(without + "\n" + line) == owned)
    }

    /// Whether a line of `.github/CODEOWNERS` outside comments starts with `/docs/design/look-exceptions.json` and names
    /// at least one owner after it (a `#` starts a comment).
    static func givesThePermanentListAnOwner(_ codeowners: String) -> Bool {
        codeowners.split(separator: "\n").contains { line in
            let words = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard words.first == "/docs/design/look-exceptions.json" else { return false }
            return words.dropFirst().prefix { !$0.hasPrefix("#") }.count > 0
        }
    }

    @Test("The two exception files say what the check needs: kinds, reasons, records, issues, families, tracked files")
    func exceptionsAreWellFormed() throws {
        let (exceptions, pending) = try Self.exceptionFiles()

        Self.record(Self.wellFormed(exceptions, pending, tracked: try Repository.trackedFiles()))
    }

    @Test("The pending list may only shrink against the target branch")
    func pendingOnlyShrinks() throws {
        guard let ref = ProcessInfo.processInfo.environment[TargetBranch.variable], !ref.isEmpty else { return }   // no pull request: nothing to compare
        let here = try LookPendingFile.decode(try Repository.text(LookPendingFile.path))

        switch try TargetBranch.lookPending(ref: ref) {
        case .refMissing:
            Issue.record(Comment(rawValue: "The target ref `\(ref)` is not in this checkout, so the pending look exceptions cannot be "
                                 + "compared with it. Fetch it (for example `git fetch origin main`) and run again."))
        case .noFile:
            return   // the pull request that creates the file
        case .file(let target):
            Self.record(Self.growth(here: here, target: target, ref: ref))
        }
    }

    // MARK: - Planted samples

    @Test("The rules catch what they must and pass what they must", arguments: PlantedLook.samples)
    func plantedSamples(sample: PlantedLook) throws {
        let found = try sample.isFound(in: LookSources.repository())

        #expect(found == sample.fails, "\(sample.fails ? "Not caught" : "Caught wrongly"): \(sample.rule) in \(sample.path): \(sample.text)")
    }

    @Test("A hit of a structural family that no entry covers fails with the message of its family",
          arguments: PlantedMessage.samples)
    func plantedMessages(sample: PlantedMessage) throws {
        let path = PlantedPlace.screen.path
        let sources = try LookSources.repository().planting([path: sample.source])
        let file = try #require(sources.file(path))
        var hits: [LookPair: [Int]] = [:]
        for (family, lines) in LookRules(sources).hits(in: file) where !lines.isEmpty {
            hits[LookPair(file: path, family: family.rawValue)] = lines.sorted()
        }

        let problems = Self.comparison(hits: hits, sources: sources, permanent: [], pending: [])

        #expect(problems == [sample.message], "\(sample.source): expected \(sample.message), read \(problems)")
    }

    private static let permanentEntry = #"{ "file": "PrestoCVNext/DesignSystem/LookCard.swift", "family": "type", "hits": 2, "kind": "sample", "adr": "0044", "reason": "The scheme's own face." }"#
    private static let pendingEntry = #"{ "file": "PrestoCVNext/Features/CVList/CVRowView.swift", "family": "colour", "hits": 1, "issue": 704 }"#
    private static let familiesLine = #""families": ["type", "colour", "number", "motion", "surface", "control", "#
        + #""textSize", "clamp", "colourSet", "symbol", "tone", "tapTarget", "label", "systemControl"]"#
    private static let tracked = ["PrestoCVNext/DesignSystem/LookCard.swift", "PrestoCVNext/Features/CVList/CVRowView.swift",
                                  "PrestoCVNext/Features/Editor/EditorNotices.swift",
                                  "PrestoCVNext/Features/Import/ImportingOverlay.swift",
                                  "PrestoCVNext/Features/Export/ExportSheetView.swift",
                                  "PrestoCVNext/Platform/PasteImportButton.swift",
                                  "docs/architecture/adr/0044-keep-the-look-in-one-folder-of-named-roles-and-shared-components.md"]

    private static func wellFormed(permanent: String = permanentEntry, pending: String = pendingEntry, families: String = familiesLine) throws -> [String] {
        let exceptions = try LookExceptionsFile.decode(#"{ "permanent": ["# + permanent + "] }")
        let pendingFile = try LookPendingFile.decode("{ " + families + #", "pending": ["# + pending + "] }")
        return Self.wellFormed(exceptions, pendingFile, tracked: Self.tracked)
    }

    /// A permanent entry of one hit for `file`, in `family`, with `kind`
    private static func entry(_ file: String, _ family: String, kind: String) -> String {
        #"{ "file": ""# + file + #"", "family": ""# + family + #"", "hits": 1, "kind": ""# + kind
            + #"", "adr": "0044", "reason": "A reason." }"#
    }

    @Test("Well-formed exception files pass, and each broken rule fails with its message")
    func wellFormedSamples() throws {
        #expect(try Self.wellFormed() == [])
        let missingRecord = try Self.wellFormed(permanent: Self.permanentEntry.replacingOccurrences(of: #""0044""#, with: #""0099""#))
        #expect(missingRecord.count == 1 && missingRecord[0].contains("cites ADR `0099`, which does not exist"), "\(missingRecord)")
        let noKind = try Self.wellFormed(permanent: Self.permanentEntry.replacingOccurrences(of: #""kind": "sample", "#, with: ""))
        #expect(noKind.count == 1 && noKind[0].contains("has the kind ``. The kinds are"), "\(noKind)")
        let look = try Self.wellFormed(permanent: Self.permanentEntry.replacingOccurrences(of: #""sample""#, with: #""look""#))
        #expect(look.count == 1 && look[0].contains("has the kind `look`. The kinds are"), "\(look)")
        let textSize = try Self.wellFormed(permanent: #"{ "file": "PrestoCVNext/Features/Editor/EditorNotices.swift", "family": "textSize", "hits": 2, "kind": "fact", "adr": "0044", "reason": "A fact." }"#)
        #expect(textSize.count == 1 && textSize[0].contains("is never permanent"), "\(textSize)")
        let overlay = "PrestoCVNext/Features/Import/ImportingOverlay.swift"
        let tapTarget = try Self.wellFormed(permanent: Self.entry(overlay, "tapTarget", kind: "fact"))
        #expect(tapTarget.count == 1 && tapTarget[0].contains("is never permanent"), "\(tapTarget)")
        let sheet = "PrestoCVNext/Features/Export/ExportSheetView.swift"
        let label = try Self.wellFormed(permanent: Self.entry(sheet, "label", kind: "sample"))
        #expect(label.count == 1 && label[0].contains("is never permanent"), "\(label)")
        let paste = "PrestoCVNext/Platform/PasteImportButton.swift"
        let control = try Self.wellFormed(permanent: Self.entry(paste, "systemControl", kind: "shim"))
        #expect(control.count == 1 && control[0].contains("is never permanent"), "\(control)")
        let behaviour = try Self.wellFormed(permanent: Self.entry(paste, "systemControl", kind: "behaviour"))
        #expect(behaviour == [], "\(behaviour)")
        let noIssue = try Self.wellFormed(pending: Self.pendingEntry.replacingOccurrences(of: #", "issue": 704"#, with: ""))
        #expect(noIssue == ["The pending exception for `PrestoCVNext/Features/CVList/CVRowView.swift` (`colour`) needs the issue that will remove it."])
        let families = try Self.wellFormed(families: Self.familiesLine.replacingOccurrences(of: #", "systemControl""#,
                                                                                              with: ""))
        #expect(families.count == 1 && families[0].contains("lists the families"), "\(families)")
        let untracked = try Self.wellFormed(pending: Self.pendingEntry.replacingOccurrences(of: "CVRowView", with: "GoneView"))
        #expect(untracked == ["`PrestoCVNext/Features/CVList/GoneView.swift` is not in the repository: remove its entry."])
    }

    private static func pendingFile(_ entries: [(file: String, family: String, hits: Int, issue: Int)], families: [String] = families) throws -> LookPendingFile {
        let lines = entries.map { #"{ "file": ""# + $0.file + #"", "family": ""# + $0.family + #"", "hits": \#($0.hits), "issue": \#($0.issue) }"# }
        let names = families.map { "\"\($0)\"" }.joined(separator: ", ")
        return try LookPendingFile.decode(#"{ "families": [\#(names)], "pending": [\#(lines.joined(separator: ", "))] }"#)
    }

    @Test("The pending list grows when a pair of family and issue has more hits than on the target, and not otherwise")
    func growthSamples() throws {
        let target = try Self.pendingFile([("A.swift", "colour", 2, 704), ("B.swift", "type", 1, 727)])

        let more = try Self.pendingFile([("A.swift", "colour", 3, 704), ("B.swift", "type", 1, 727)])
        let newIssue = try Self.pendingFile([("A.swift", "colour", 2, 704), ("B.swift", "type", 1, 727), ("C.swift", "type", 1, 699)])
        let fewer = try Self.pendingFile([("A.swift", "colour", 1, 704)])
        let newFamily = try Self.pendingFile([("A.swift", "colour", 2, 704), ("C.swift", "label", 4, 729)], families: Self.families + ["label"])
        let moved = try Self.pendingFile([("A.swift", "colour", 1, 704), ("A2.swift", "colour", 1, 704), ("B.swift", "type", 1, 727)])
        let targetWithout = try Self.pendingFile([("A.swift", "colour", 2, 704)], families: Self.families.filter { $0 != "label" })

        #expect(Self.growth(here: more, target: target, ref: "origin/main") == [
            "Pending look exceptions grew: `colour`, issue #704: 3 hits here, 2 on `origin/main`. The pending list may only shrink. Move "
                + "the value into the design system. A new rule brings pending entries only in the pull request that adds its family to `families`.",
        ])
        #expect(Self.growth(here: newIssue, target: target, ref: "origin/main").count == 1)
        #expect(Self.growth(here: fewer, target: target, ref: "origin/main") == [])
        #expect(Self.growth(here: newFamily, target: targetWithout, ref: "origin/main") == [])
        #expect(Self.growth(here: moved, target: target, ref: "origin/main") == [])
    }

    @Test("Two tones with one symbol pass only as far as the exception files count them; an empty entry fails")
    func toneComparisonSamples() throws {
        let alert = "exclamationmark.triangle"
        let shared = LookStructure.SharedSymbol(tone: "caution", earlier: "problem", symbol: alert, role: "alert",
                                                earlierRole: "alert")
        let third = LookStructure.SharedSymbol(tone: "done", earlier: "problem", symbol: alert, role: "alert",
                                               earlierRole: "alert")
        let one = try Self.pendingFile([(LookRules.tone, "tone", 1, 702)]).pending
        let two = try Self.pendingFile([(LookRules.tone, "tone", 2, 702)]).pending
        let elsewhere = try Self.pendingFile([(LookRules.tone, "tone", 1, 702), ("A.swift", "tone", 1, 702)]).pending
        let message = "`Tone.problem` and `Tone.caution` show the same symbol, `exclamationmark.triangle`. A tone must "
            + "not differ from another by colour alone: give it its own symbol, or list it in "
            + "docs/design/look-pending.json with the issue that will."
        let pendingFile = "docs/design/look-pending.json"

        #expect(Self.toneComparison(shared: [shared], permanent: [], pending: one) == [])
        #expect(Self.toneComparison(shared: [shared], permanent: [], pending: []) == [message])
        #expect(Self.toneComparison(shared: [shared, third], permanent: [], pending: one).count == 2)
        #expect(Self.toneComparison(shared: [shared], permanent: [], pending: two) == [
            "The exception files count 2 `tone` hits in `PrestoCVNext/DesignSystem/Tone.swift`; the file has 1. "
                + "An entry covers exactly the hits it counts.",
        ])
        #expect(Self.toneComparison(shared: [], permanent: [], pending: one) == [
            "`PrestoCVNext/DesignSystem/Tone.swift` has no `tone` hit any more: remove its entry from \(pendingFile).",
        ])
        #expect(Self.toneComparison(shared: [shared], permanent: [], pending: elsewhere) == [
            "`A.swift` has no `tone` hit any more: remove its entry from \(pendingFile).",
        ])
    }

    @Test("A tone is counted when an earlier tone shows its symbol, for each name of a case line and in each form",
          arguments: PlantedTone.samples)
    func plantedTones(sample: PlantedTone) throws {
        let file = LookSources.File(path: LookRules.tone, source: sample.source)
        // An entry counts one hit or more: a sample with no hit is compared with no entry
        let counted = sample.hits == 0 ? [] : try Self.pendingFile([(LookRules.tone, "tone", sample.hits, 702)]).pending

        #expect(Self.toneProblems(in: file, systemNames: Self.plantedNames, permanent: [], pending: counted) == [],
                "\(sample.lines)")
        #expect(Self.toneProblems(in: file, systemNames: Self.plantedNames, permanent: [], pending: []).count
                    == sample.hits, "\(sample.lines)")
    }

    @Test("A Tone.swift whose symbol switch the check cannot read fails, with a pending entry or without one")
    func unreadToneSwitch() throws {
        let path = "PrestoCVNext/DesignSystem/Tone.swift"
        let real = PlantedTone(lines: ["case .problem, .caution: Symbol.alert", "case .done: Symbol.done"], hits: 1)
            .source
        let glyph = real.replacingOccurrences(of: "var symbol: Symbol", with: "var glyph: Symbol")
        let renamed = LookSources.File(path: path, source: glyph)
        let defaultOnly = PlantedTone(lines: ["default: Symbol.alert"], hits: 0).source
        let noCaseLine = LookSources.File(path: path, source: defaultOnly)
        let nameless = PlantedTone(lines: ["case let tone: .alert"], hits: 0).source
        let noCaseName = LookSources.File(path: path, source: nameless)
        // The comparison reads with the pattern of the one form, so a switch with no case line of that form reads no
        // tone: it gets this message, not one message for each line
        let whereOnly = PlantedTone(lines: ["case .problem where flag: Symbol.alert", "default: Symbol.done"], hits: 0)
        let noCaseOfTheForm = LookSources.File(path: path, source: whereOnly.source)
        let one = try Self.pendingFile([(path, "tone", 1, 702)]).pending
        let unread = "`PrestoCVNext/DesignSystem/Tone.swift` has no `switch` of `var symbol: Symbol` with a case line "
            + "the check reads (`case .problem: Symbol.alert`), so it cannot tell whether two tones show the same "
            + "symbol. Keep the symbol of each tone in that switch, or change the check with the file."
        func problems(_ file: LookSources.File, _ pending: [LookPendingFile.Entry]) -> [String] {
            Self.toneProblems(in: file, systemNames: Self.plantedNames, permanent: [], pending: pending)
        }

        #expect(problems(renamed, []) == [unread])
        #expect(problems(renamed, one) == [unread])
        #expect(problems(noCaseLine, []) == [unread])
        #expect(problems(noCaseName, one) == [unread])
        #expect(problems(noCaseOfTheForm, []) == [unread])
        #expect(problems(noCaseOfTheForm, one) == [unread])
        let readable = LookSources.File(path: path, source: real)
        #expect(problems(readable, one) == [])
    }

    /// The message for a line of the symbol switch of `Tone.swift`, line `line`, that the check does not read whole
    private static func unreadLine(_ line: Int, in path: String = "PrestoCVNext/DesignSystem/Tone.swift") -> String {
        "`\(path):\(line)`: the check cannot read all of this line of the `switch` of `var symbol: Symbol`. It "
            + "reads case lines of the form `case .problem: Symbol.alert` and nothing else, so it cannot tell which "
            + "symbol the tones of this switch show. Write each case as `case .<tone>: Symbol.<role>`, or change the "
            + "check with the file."
    }

    @Test("A line of the symbol switch that the check does not read whole fails, and nothing else is said",
          arguments: UnreadToneLines.samples)
    func unreadToneLines(sample: UnreadToneLines) throws {
        let file = LookSources.File(path: "PrestoCVNext/DesignSystem/Tone.swift", source: sample.source)
        let one = try Self.pendingFile([("PrestoCVNext/DesignSystem/Tone.swift", "tone", 1, 702)]).pending
        let messages = sample.unread.map { Self.unreadLine($0) }

        #expect(Self.toneProblems(in: file, systemNames: Self.plantedNames, permanent: [], pending: []) == messages)
        #expect(Self.toneProblems(in: file, systemNames: Self.plantedNames, permanent: [], pending: one) == messages)
    }

    @Test("A switch the check reads whole passes the guard: the verdict is the comparison's")
    func wholeToneSwitchesPassTheGuard() throws {
        let path = "PrestoCVNext/DesignSystem/Tone.swift"
        let one = try Self.pendingFile([(path, "tone", 1, 702)]).pending
        let two = try Self.pendingFile([(path, "tone", 2, 702)]).pending
        let others = ["case .caution: Symbol.advice", "case .done: Symbol.done"]
        // White space of any kind may stand between the pieces of a case line, line breaks included
        let nextLine = PlantedTone(lines: ["case .problem:", "    Symbol.alert"] + others, hits: 0)
        let namesOverTwoLines = PlantedTone(lines: ["case .problem,", "    .caution: Symbol.alert",
                                                    "case .done: Symbol.done"], hits: 1)
        let returnedRoles = PlantedTone(lines: ["case .problem: return .advice", "case .caution: return .alert",
                                                "case .done: return .done"], hits: 0)
        let returned = PlantedTone(lines: ["case .problem: return .alert", "case .caution: return .alert",
                                           "case .done: return .done"], hits: 1)
        let together = PlantedTone(lines: ["case .problem, .caution, .done: Symbol.alert"], hits: 2)
        // White space before the colon, before a comma of the list of names, and after `return`
        let spaceBeforeColon = PlantedTone(lines: ["case .problem : Symbol.alert"] + others, hits: 0)
        let spaceBeforeComma = PlantedTone(lines: ["case .problem , .caution: Symbol.alert", "case .done: Symbol.done"],
                                           hits: 1)
        let roleAfterReturn = PlantedTone(lines: ["case .problem: return", "    .alert",
                                                  "case .caution: return Symbol.advice",
                                                  "case .done: return Symbol.done"], hits: 0)
        // A role that ends or starts with `case` is a role like any other
        let endsInCase = PlantedTone(lines: ["case .problem: Symbol.alert", "case .caution: Symbol.briefcase",
                                             "case .done: Symbol.done"], hits: 0)
        let startsWithCase = PlantedTone(lines: ["case .problem: Symbol.alert", "case .caution: Symbol.caseStudy",
                                                 "case .done: Symbol.done"], hits: 0)
        // Comments are blanked, and tabs are white space
        let commented = PlantedTone(lines: ["case .problem: Symbol.alert // the mark", "// the tone that works",
                                            "case .caution:\tSymbol.advice", "case .done: Symbol.done"], hits: 0)
            .source.replacingOccurrences(of: "        case .", with: "\t\tcase .")
            .replacingOccurrences(of: "        // the tone", with: "\t\t// the tone")
        func problems(_ source: String, _ pending: [LookPendingFile.Entry]) -> [String] {
            Self.toneProblems(in: LookSources.File(path: path, source: source), systemNames: Self.plantedNames,
                              permanent: [], pending: pending)
        }
        // Since #702 the real switch gives each tone a symbol of its own: it passes with no entry
        let real = try Self.toneProblems(in: LookSources.repository(), permanent: [], pending: [])

        #expect(real == [])
        #expect(problems(nextLine.source, []) == [])
        #expect(problems(namesOverTwoLines.source, one) == [])
        #expect(problems(namesOverTwoLines.source, []).count == 1)
        #expect(problems(returnedRoles.source, []) == [])
        #expect(problems(returned.source, one) == [])
        #expect(problems(returned.source, []).count == 1)
        #expect(problems(spaceBeforeColon.source, []) == [])
        #expect(problems(spaceBeforeComma.source, one) == [])
        #expect(problems(spaceBeforeComma.source, []).count == 1)
        #expect(problems(roleAfterReturn.source, []) == [])
        #expect(problems(together.source, two) == [])
        #expect(problems(together.source, one).count == 2)
        #expect(problems(endsInCase.source, []) == [])
        #expect(problems(startsWithCase.source, []) == [])
        #expect(!commented.contains("    case") && commented.contains("\t\tcase .caution:\tSymbol.advice"))
        #expect(problems(commented, []) == [])
    }

    @Test("The check of the repository fails on a line of the planted Tone.swift that it does not read whole")
    func toneCheckReadsTheWholeSwitch() throws {
        let tone = "PrestoCVNext/DesignSystem/Tone.swift"
        let one = try Self.pendingFile([(tone, "tone", 1, 702)]).pending
        let planted = try LookSources.repository().planting([tone: UnreadToneLines.samples[0].source])
        let problems = try Self.toneProblems(in: planted, permanent: [], pending: one)

        #expect(UnreadToneLines.samples[0].description.hasPrefix("case .problem: Symbol.alert.name.isEmpty"))
        #expect(problems == [Self.unreadLine(4)])
    }

    /// The `Symbols.swift` of every planted `Tone.swift`: it names every role the samples use, each with its own system
    /// name, but `done` and `selectedBadge`, which give one
    private static let plantedSymbols = """
        enum Symbol: CaseIterable, Sendable {
            case alert
            case advice
            case done
            case selected
            case selectedBadge
            case briefcase
            case caseStudy

            var name: String {
                switch self {
                case .alert: "exclamationmark.triangle"
                case .advice: "exclamationmark.circle"
                case .done: "checkmark.circle.fill"
                case .selected: "checkmark"
                case .selectedBadge: "checkmark.circle.fill"
                case .briefcase: "briefcase"
                case .caseStudy: "book"
                }
            }
        }
        """

    /// The system names of `plantedSymbols`, as the check reads them
    private static let plantedNames = LookStructure.systemNames(
        inSymbols: LookSources.File(path: "PrestoCVNext/DesignSystem/Symbols.swift", source: plantedSymbols)
    )

    @Test("Two tones that name two roles of one system symbol show the same symbol; two system symbols pass")
    func toneComparesSystemNames() throws {
        let symbols = LookSources.File(path: "PrestoCVNext/DesignSystem/Symbols.swift", source: Self.plantedSymbols)
        let names = LookStructure.systemNames(inSymbols: symbols)
        let same = PlantedTone(lines: ["case .problem: Symbol.done", "case .caution: Symbol.advice",
                                       "case .done: Symbol.selectedBadge"], hits: 1)
        let apart = PlantedTone(lines: ["case .problem: Symbol.done", "case .caution: Symbol.advice",
                                        "case .done: Symbol.selected"], hits: 0)
        let found = try #require(LookStructure.sharedSymbols(
            inTones: LookSources.File(path: LookRules.tone, source: same.source), systemNames: names
        ))
        let message = "`Tone.problem` and `Tone.done` show the same symbol, `checkmark.circle.fill` (the roles `done` "
            + "and `selectedBadge`). A tone must not differ from another by colour alone: give it its own symbol, or "
            + "list it in docs/design/look-pending.json with the issue that will."
        let badge = "checkmark.circle.fill"

        #expect(names == ["alert": "exclamationmark.triangle", "advice": "exclamationmark.circle", "done": badge,
                          "selected": "checkmark", "selectedBadge": badge, "briefcase": "briefcase",
                          "caseStudy": "book"])
        #expect(found.count == 1, "\(found)")
        #expect(Self.toneComparison(shared: found, permanent: [], pending: []) == [message])
        let other = LookSources.File(path: LookRules.tone, source: apart.source)
        #expect(LookStructure.sharedSymbols(inTones: other, systemNames: names) == [])
    }

    @Test("The check of the repository reads the system names from the Symbols.swift beside the Tone.swift")
    func toneCheckReadsSymbolsFile() throws {
        let same = PlantedTone(lines: ["case .problem: Symbol.done", "case .caution: Symbol.advice",
                                       "case .done: Symbol.selectedBadge"], hits: 1)
        let apart = PlantedTone(lines: ["case .problem: Symbol.done", "case .caution: Symbol.advice",
                                        "case .done: Symbol.selected"], hits: 0)
        let symbols = "PrestoCVNext/DesignSystem/Symbols.swift"
        let tone = "PrestoCVNext/DesignSystem/Tone.swift"
        let repository = try LookSources.repository()
        let message = "`Tone.problem` and `Tone.done` show the same symbol, `checkmark.circle.fill` (the roles `done` "
            + "and `selectedBadge`). A tone must not differ from another by colour alone: give it its own symbol, or "
            + "list it in docs/design/look-pending.json with the issue that will."

        let shared = repository.planting([symbols: Self.plantedSymbols, tone: same.source])
        #expect(try Self.toneProblems(in: shared, permanent: [], pending: []) == [message])
        let distinct = repository.planting([symbols: Self.plantedSymbols, tone: apart.source])
        #expect(try Self.toneProblems(in: distinct, permanent: [], pending: []) == [])
    }

    /// The message for the case line on line `line` of a `Tone.swift`, whose role `role` the `Symbols.swift` beside it
    /// does not name
    private static func unnamedRole(_ line: Int, _ role: String,
                                    in path: String = "PrestoCVNext/DesignSystem/Tone.swift") -> String {
        "`\(path):\(line)`: `Symbol.\(role)` is not a role that `PrestoCVNext/DesignSystem/Symbols.swift` names with "
            + "`case .\(role): \"<name>\"`, so the check cannot tell which symbol this tone shows. Name a case of "
            + "`Symbol` on the line, or change the check with the file."
    }

    @Test("A role that Symbols.swift does not name fails on its case line, with a pending entry or without one",
          arguments: UnnamedToneRoles.samples)
    func unnamedToneRoles(sample: UnnamedToneRoles) throws {
        let file = LookSources.File(path: "PrestoCVNext/DesignSystem/Tone.swift", source: sample.tone)
        let symbols = sample.symbols.map { source in
            LookSources.File(path: "PrestoCVNext/DesignSystem/Symbols.swift", source: source)
        }
        let names = LookStructure.systemNames(inSymbols: symbols)
        let one = try Self.pendingFile([("PrestoCVNext/DesignSystem/Tone.swift", "tone", 1, 702)]).pending
        let messages = sample.unnamed.map { Self.unnamedRole($0.line, $0.role) }

        #expect(Self.toneProblems(in: file, systemNames: names, permanent: [], pending: []) == messages)
        #expect(Self.toneProblems(in: file, systemNames: names, permanent: [], pending: one) == messages)
    }

    @Test("A line the check does not read speaks before a role that Symbols.swift does not name")
    func unreadLinesComeBeforeUnnamedRoles() throws {
        let both = UnreadToneLines(["case .problem: Symbol.alert.fallback", "case .caution: Symbol.warning",
                                    "case .done: Symbol.done"], unread: [4])
        let file = LookSources.File(path: "PrestoCVNext/DesignSystem/Tone.swift", source: both.source)
        let one = try Self.pendingFile([("PrestoCVNext/DesignSystem/Tone.swift", "tone", 1, 702)]).pending

        #expect(Self.toneProblems(in: file, systemNames: [:], permanent: [], pending: []) == [Self.unreadLine(4)])
        #expect(Self.toneProblems(in: file, systemNames: Self.plantedNames, permanent: [], pending: one)
                    == [Self.unreadLine(4)])
    }

    @Test("The check of the repository fails on a role that the Symbols.swift beside the Tone.swift does not name")
    func toneCheckNamesEveryRole() throws {
        let tone = "PrestoCVNext/DesignSystem/Tone.swift"
        let symbols = "PrestoCVNext/DesignSystem/Symbols.swift"
        let one = try Self.pendingFile([(tone, "tone", 1, 702)]).pending
        let repository = try LookSources.repository()
        let realTone = try #require(repository.file(tone)).source
        // The case lines of the real switch: each names a role, which a Symbols.swift with no case line does not name
        let realCases = realTone.components(separatedBy: "\n").enumerated().compactMap { index, line in
            let words = line.trimmingCharacters(in: .whitespaces)
            return words.hasPrefix("case .") && words.contains(": Symbol.")
                ? Self.unnamedRole(index + 1, String(words.split(separator: ".").last ?? "")) : nil
        }

        let warned = try Self.toneProblems(in: repository.planting([tone: UnnamedToneRoles.samples[0].tone]),
                                           permanent: [], pending: one)
        let nameless = try Self.toneProblems(in: repository.planting([symbols: UnnamedToneRoles.nameless]),
                                             permanent: [], pending: [])

        #expect(UnnamedToneRoles.samples[0].tone.contains("static var warning: Symbol { .alert }"))
        #expect(warned == [Self.unnamedRole(5, "warning")])
        #expect(realCases.count == 4)
        #expect(nameless == realCases)
    }
}

/// A `switch` of `Tone.symbol` and the number of its cases that show the symbol of an earlier case.
struct PlantedTone: Sendable, CustomStringConvertible {
    let lines: [String]
    let hits: Int

    var description: String { lines.joined(separator: " / ") }

    /// A `Tone.swift` whose `var symbol` switches on these lines, beside a `var mark` that shows no symbol.
    var source: String {
        let cases = lines.map { "        " + $0 }.joined(separator: "\n")
        return "enum Tone {\n    var symbol: Symbol {\n        switch self {\n" + cases + "\n        }\n    }\n\n"
            + "    var mark: AnyShapeStyle {\n        switch self {\n        case .problem: AnyShapeStyle(.secondary)\n"
            + "        case .caution: AnyShapeStyle(.secondary)\n        }\n    }\n}\n"
    }

    static let samples: [PlantedTone] = [
        PlantedTone(lines: ["case .problem, .caution: Symbol.alert", "case .done: Symbol.done"], hits: 1),
        PlantedTone(lines: ["case .problem: .alert", "case .caution: .alert", "case .done: .done"], hits: 1),
        PlantedTone(lines: ["case .problem, .caution, .done: Symbol.alert"], hits: 2),
        PlantedTone(
            lines: ["case .problem: return Symbol.alert", "case .caution: return .advice",
                    "case .done: return Symbol.done"],
            hits: 0
        ),
    ]
}

/// A `Tone.swift` whose `switch` of `var symbol` holds lines the check does not read whole, and those lines.
struct UnreadToneLines: Sendable, CustomStringConvertible {
    let description: String
    let source: String
    let unread: [Int]

    /// A `PlantedTone` of these lines; `header` replaces the line `switch self {` of `var symbol`, and `inGet` wraps
    /// the switch in `get { ... }`, which moves the case lines one line down.
    init(_ lines: [String], unread: [Int], header: String = "switch self {", inGet: Bool = false) {
        var source = PlantedTone(lines: lines, hits: 0).source
        let head = "    var symbol: Symbol {\n        switch self {\n"
        let end = "\n        }\n    }\n\n    var mark"
        source = source.replacingOccurrences(of: head, with: "    var symbol: Symbol {\n        \(header)\n")
        if inGet {
            source = source.replacingOccurrences(of: "    var symbol: Symbol {\n",
                                                 with: "    var symbol: Symbol {\n        get {\n")
                .replacingOccurrences(of: end, with: "\n        }\n        }\n    }\n\n    var mark")
        }
        description = lines.joined(separator: " / ") + (header == "switch self {" ? "" : " under \(header)")
            + (inGet ? " in get" : "")
        self.source = source
        self.unread = unread
    }

    private static let others = ["case .caution: Symbol.advice", "case .done: Symbol.done"]

    /// The first case line of a `PlantedTone` is line 4 of its file.
    static let samples: [UnreadToneLines] = [
        // Something after the role, or a role that starts an expression
        UnreadToneLines(["case .problem: Symbol.alert.name.isEmpty ? .done : .done"] + others, unread: [4]),
        UnreadToneLines(["case .problem: Symbol.alert.fallback"] + others, unread: [4]),
        UnreadToneLines(["case .problem: .alert == mark ? .done : .advice"] + others, unread: [4]),
        // A default, with or without a space before its colon, and an unknown default
        UnreadToneLines(["case .done: Symbol.done", "default: Symbol.alert"], unread: [5]),
        UnreadToneLines(["case .problem: Symbol.alert", "case .caution: Symbol.advice", "default : Symbol.done"],
                        unread: [6]),
        // A symbol that is not a role: a computed symbol, a constant, an initialiser, a choice
        UnreadToneLines(["case .problem: Symbol.alert", "case .caution: Self.mark", "case .done: Symbol.done"],
                        unread: [5]),
        UnreadToneLines(["case .problem: Symbol.alert", "case .caution: warning", "case .done: Symbol.done"],
                        unread: [5]),
        UnreadToneLines(["case .problem: Symbol.alert", "case .caution: Symbol(rawValue: \"alert\")!",
                         "case .done: Symbol.done"], unread: [5]),
        UnreadToneLines(["case .problem: Symbol.alert", "case .caution: flag ? .alert : .done",
                         "case .done: Symbol.done"], unread: [5]),
        // The list of names is closed, and nothing follows the role
        UnreadToneLines(["case .problem where flag: Symbol.alert"] + others, unread: [4]),
        UnreadToneLines(["case .problem: Symbol.alert", "case .caution: Symbol.advice", "case .done: Symbol.done;"],
                        unread: [6]),
        UnreadToneLines(["case .problem: Symbol.alert", "case .caution: Symbol.advice",
                         "@unknown default: Symbol.done"], unread: [6]),
        // One message for each line that holds unread text, in the order of the file
        UnreadToneLines(["case .problem: Self.first", "case .caution: Symbol.alert", "case .done: second"],
                        unread: [4, 6]),
        UnreadToneLines(["case .problem: Symbol.alert", "print(self)"] + others, unread: [5]),
        UnreadToneLines(["case .problem: Symbol.alert"] + others, unread: [3], header: "switch severity {"),
        UnreadToneLines(["case .problem: Symbol.alert"] + others, unread: [3, 9], inGet: true),
        UnreadToneLines(["case .problem: Symbol.alert", "#if os(iOS)", "case .caution: Symbol.advice", "#endif",
                         "case .done: Symbol.done"], unread: [5, 7]),
        // A nested switch: the outer label that has no role, and the four lines of the nested switch
        UnreadToneLines(["case .problem: Symbol.alert", "case .caution:", "    switch flag {",
                         "    case true: Symbol.advice", "    default: Symbol.done", "    }",
                         "case .done: Symbol.done"], unread: [5, 6, 7, 8, 9]),
    ]
}

/// A `Tone.swift` whose `switch` of `var symbol` names roles, a `Symbols.swift` beside it (nil: none), and the case
/// lines whose role that file does not name.
struct UnnamedToneRoles: Sendable, CustomStringConvertible {
    let description: String
    let tone: String
    let symbols: String?
    let unnamed: [(line: Int, role: String)]

    /// A `PlantedTone` of these lines, with `after` at the end of the file
    init(_ lines: [String], after: String = "", symbols: String?, unnamed: [(line: Int, role: String)]) {
        description = lines.joined(separator: " / ") + (after.isEmpty ? "" : " and an extension")
            + (symbols == nil ? ", no Symbols.swift" : "")
        tone = PlantedTone(lines: lines, hits: 0).source + after
        self.symbols = symbols
        self.unnamed = unnamed
    }

    /// A `Symbols.swift` that names `alert`, `done` and `advice`, and no `warning`
    static let noWarning = """
        enum Symbol: CaseIterable, Sendable {
            case alert
            case done
            case advice

            var name: String {
                switch self {
                case .alert: "exclamationmark.triangle"
                case .done: "checkmark.circle.fill"
                case .advice: "exclamationmark.circle"
                }
            }
        }
        """

    /// A `Symbols.swift` whose `name` has no case line
    static let nameless = """
        enum Symbol: CaseIterable, Sendable {
            case alert
            case done

            var name: String { "plus" }
        }
        """

    private static let warned = ["case .problem: Symbol.alert", "case .caution: Symbol.warning",
                                 "case .done: Symbol.done"]
    private static let realForm = ["case .problem, .caution: Symbol.alert", "case .done: Symbol.done"]

    /// The first case line of a `PlantedTone` is line 4 of its file.
    static let samples: [UnnamedToneRoles] = [
        // A static member of `Symbol` in an extension: the file compiles, and the role is not a case
        UnnamedToneRoles(warned, after: "\nextension Symbol {\n    static var warning: Symbol { .alert }\n}\n",
                         symbols: noWarning, unnamed: [(5, "warning")]),
        UnnamedToneRoles(warned, symbols: noWarning, unnamed: [(5, "warning")]),
        UnnamedToneRoles(["case .problem, .caution: Symbol.warning", "case .done: Symbol.done"], symbols: noWarning,
                         unnamed: [(4, "warning")]),
        // No system names at all: every case line fails
        UnnamedToneRoles(realForm, symbols: nil, unnamed: [(4, "alert"), (5, "done")]),
        UnnamedToneRoles(realForm, symbols: nameless, unnamed: [(4, "alert"), (5, "done")]),
        // A role on two case lines fails on each; the line is the one of the word `case`
        UnnamedToneRoles(["case .problem: Symbol.warning", "case .caution: .warning", "case .done: Symbol.done"],
                         symbols: noWarning, unnamed: [(4, "warning"), (5, "warning")]),
        UnnamedToneRoles(["case .problem: Symbol.alert", "case .caution:", "    Symbol.warning",
                          "case .done: Symbol.done"], symbols: noWarning, unnamed: [(5, "warning")]),
    ]
}

// MARK: - The planted samples

/// What a planted sample is read by: a family, `aComponentTakesRoles` or `noLookTypeOutsideTheFolder`.
enum PlantedRule: Sendable, CustomStringConvertible {
    case family(LookFamily)
    case componentTakesRoles
    case lookType
    case typeFollowsTheTextSize

    var description: String {
        switch self {
        case .family(let family): "the family \(family.rawValue)"
        case .componentTakesRoles: "a component takes roles"
        case .lookType: "no look type outside the folder"
        case .typeFollowsTheTextSize: "type follows the text size"
        }
    }
}

/// Where a planted sample is planted.
enum PlantedPlace: Sendable {
    case screen, platform, folder
    case file(String)

    var path: String {
        switch self {
        case .screen: "PrestoCVNext/Features/Planted.swift"
        case .platform: "PrestoCVNext/Platform/Planted.swift"
        case .folder: "PrestoCVNext/DesignSystem/Planted.swift"
        case .file(let path): path
        }
    }
}

/// A sample of SPEC.md, planted as a file of its own among the files of the repository, with the role list of the real
/// `Typography.swift` (unless the sample is that file). An open brace is closed at the end of the sample. `beside`
/// holds more files, by path, planted with it (a component of the folder that a screen sample uses).
struct PlantedLook: Sendable, CustomStringConvertible {
    let rule: PlantedRule
    let place: PlantedPlace
    let text: String
    let fails: Bool
    let beside: [String: String]

    init(_ rule: PlantedRule, _ place: PlantedPlace, _ text: String, fails: Bool, beside: [String: String] = [:]) {
        self.rule = rule
        self.place = place
        self.text = text
        self.fails = fails
        self.beside = beside
    }

    var path: String { place.path }
    var description: String { "\(rule): \(text)" }

    /// The sample with its open braces closed.
    var source: String {
        let open = text.filter { $0 == "{" }.count - text.filter { $0 == "}" }.count
        return text + String(repeating: "\n}", count: max(0, open))
    }

    /// Whether the rule of the sample finds it.
    func isFound(in repository: LookSources) -> Bool {
        let sources = repository.planting(beside.merging([path: source]) { $1 })
        guard let file = sources.file(path) else { return false }
        switch rule {
        case .family(let family):
            return !(LookRules(sources).hits(in: file)[family] ?? []).isEmpty
        case .componentTakesRoles:
            return !LookStructure.componentProblems(in: file, viewTypes: LookStructure.viewTypes(of: sources)).isEmpty
        case .lookType:
            return LookSources.isScreen(path) && !LookStructure.lookTypes(in: file).isEmpty
        case .typeFollowsTheTextSize:
            return !LookStructure.fixedSizeFonts(in: file).isEmpty || !LookStructure.platformFonts(in: file).isEmpty
        }
    }

    static let samples: [PlantedLook] = [
        PlantedLook(.family(.type), .screen, #"Text("a").font(.headline)"#, fails: true),
        PlantedLook(.family(.type), .screen, #".font(.system(size: 12))"#, fails: true),
        PlantedLook(.family(.type), .screen, #".fontWeight(.bold)"#, fails: true),
        PlantedLook(.family(.type), .screen, #".bold()"#, fails: true),
        PlantedLook(.family(.type), .screen, #".italic(true)"#, fails: true),
        PlantedLook(.family(.type), .screen, #".monospacedDigit()"#, fails: true),
        PlantedLook(.family(.type), .screen, #".textCase(.uppercase)"#, fails: true),
        PlantedLook(.family(.type), .screen, #"let f = Font.body"#, fails: true),
        PlantedLook(.family(.type), .screen, #".font(big ? .headline : .note)"#, fails: true),
        PlantedLook(.family(.type), .screen, #".font(titleFont)"#, fails: true),
        PlantedLook(.family(.type), .screen, #".underline()"#, fails: true),
        PlantedLook(.family(.type), .screen, #".strikethrough()"#, fails: true),
        PlantedLook(.family(.type), .screen, #".textScale(.secondary)"#, fails: true),
        PlantedLook(.family(.type), .screen, #".baselineOffset(2)"#, fails: true),
        PlantedLook(.family(.type), .screen, #".environment(\.font, titleFont)"#, fails: true),
        PlantedLook(.family(.type), .screen, #"label.font = titleFont"#, fails: true),
        PlantedLook(.family(.type), .screen, #".font(Font.system(size: 12))"#, fails: true),
        PlantedLook(.family(.type), .screen, #"private var titleFont: Font { .headline }"#, fails: true),
        PlantedLook(.family(.type), .folder, #"font(.footnote)"#, fails: true),
        PlantedLook(.family(.type), .screen, #".font(.lead)"#, fails: false),
        PlantedLook(.family(.type), .screen, #".font(big ? .lead : .note)"#, fails: false),
        PlantedLook(.family(.type), .screen, #"Text("a").figure()"#, fails: false),
        PlantedLook(.family(.type), .screen, #"// .font(.headline)"#, fails: false),
        PlantedLook(.family(.type), .screen, #".font(Font.lead)"#, fails: false),
        PlantedLook(.family(.type), .file("PrestoCVNext/DesignSystem/Typography.swift"), #"static var lead: Font { .headline }"#, fails: false),
        PlantedLook(.family(.colour), .screen, #".foregroundStyle(.red)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #".tint(.accentColor)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"flag ? .orange : .green"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"Color.white"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"Color(red: 1, green: 0, blue: 0)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"Color(.sRGB, red: 1, green: 0, blue: 0)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"Color("Brand")"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"Color(.accentPressed)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"Color(uiColor: .label)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"UIColor.systemRed"#, fails: true),
        PlantedLook(.family(.colour), .screen, #".background(.systemGroupedBackground)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"ColorResource(name: "X", bundle: .main)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #".tint(.cautionMark)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #".colorMultiply(shade)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #".grayscale(1)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #".saturation(0)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #".blendMode(.multiply)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #".preferredColorScheme(.dark)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"@Environment(\.colorScheme) private var scheme"#, fails: true),
        PlantedLook(.family(.colour), .screen, #".accentColor(.statusProblem)"#, fails: true),
        PlantedLook(.family(.colour), .screen, #".foregroundStyle(.secondary)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #".tint(Color.secondary)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"Color.clear"#, fails: false),
        PlantedLook(.family(.colour), .screen, #".foregroundStyle(.statusProblem)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #".tint(flag ? Color.filledControl : nil)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"let r = rgb.red"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"swatch(green: rgb.green)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"Image(systemName: name)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #".font(.system(size: size))"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"case .red: go()"#, fails: false),
        PlantedLook(.family(.colour), .screen, #".foregroundStyle(.separator)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #".foregroundStyle(.placeholder)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #".foregroundStyle(.quaternary)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #".background(.fill)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #".tint(.link)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #".background(.windowBackground)"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"case .accent: go()"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"case .ok: .green"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"case .ok: flag ? .red : .blue"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"case .accent: .accent"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"colors: [.red]"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"{.red}"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"Color.red"#, fails: true),
        PlantedLook(.family(.colour), .screen, #"case .red:"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"case red, green"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"case .tint(colour: .red):"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"rgb.red"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"green: rgb.green"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"values[0].red"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"make().red"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"rgb!.red"#, fails: false),
        PlantedLook(.family(.colour), .screen, #"map(\.red)"#, fails: false),
        PlantedLook(.family(.number), .screen, #".padding(12)"#, fails: true),
        PlantedLook(.family(.number), .screen, #".frame(width: 44)"#, fails: true),
        PlantedLook(.family(.number), .screen, #"spacing: Spacing.small / 2"#, fails: true),
        PlantedLook(.family(.number), .screen, #".opacity(0.4)"#, fails: true),
        PlantedLook(.family(.number), .screen, #".lineLimit(2)"#, fails: true),
        PlantedLook(.family(.number), .screen, #".padding(0x10)"#, fails: true),
        PlantedLook(.family(.number), .screen, #".padding(1_0)"#, fails: true),
        PlantedLook(.family(.number), .screen, #".opacity(5e-1)"#, fails: true),
        PlantedLook(.family(.number), .platform, #".padding(12)"#, fails: true),
        PlantedLook(.family(.number), .platform, #"layer.cornerRadius = 8"#, fails: true),
        PlantedLook(.family(.number), .platform, #"UIEdgeInsets(top: 8, left: 0, bottom: 0, right: 0)"#, fails: true),
        PlantedLook(.family(.number), .platform, #"UIFont.systemFont(ofSize: 12)"#, fails: true),
        PlantedLook(.family(.number), .folder, #".padding(12)"#, fails: true),
        PlantedLook(.family(.number), .screen, #".padding(Spacing.medium)"#, fails: false),
        PlantedLook(.family(.number), .screen, #"offset + 1"#, fails: false),
        PlantedLook(.family(.number), .screen, #"HStack(spacing: 0)"#, fails: false),
        PlantedLook(.family(.number), .screen, #"$0"#, fails: false),
        PlantedLook(.family(.number), .screen, #"title2"#, fails: false),
        PlantedLook(.family(.number), .screen, #".padding(0x1)"#, fails: false),
        PlantedLook(.family(.number), .screen, #".padding(0_1)"#, fails: false),
        PlantedLook(.family(.number), .platform, #"static let zoomLimit: CGFloat = 4"#, fails: false),
        PlantedLook(.family(.number), .folder, #"private static let arrowOpacity = 0.5"#, fails: false),
        PlantedLook(.family(.motion), .screen, #"withAnimation { x = 1 }"#, fails: true),
        PlantedLook(.family(.motion), .screen, #".animation(.easeInOut, value: x)"#, fails: true),
        PlantedLook(.family(.motion), .screen, #".transition(.opacity)"#, fails: true),
        PlantedLook(.family(.motion), .screen, #"@Environment(\.accessibilityReduceMotion) var r"#, fails: true),
        PlantedLook(.family(.motion), .screen, #".symbolEffect(.bounce)"#, fails: true),
        PlantedLook(.family(.motion), .screen, #".matchedGeometryEffect(id: 1, in: ns)"#, fails: true),
        PlantedLook(.family(.motion), .screen, #"PhaseAnimator(steps) { step in Text("a") }"#, fails: true),
        PlantedLook(.family(.motion), .screen, #"KeyframeAnimator(initialValue: start) { value in Text("a") } keyframes: { _ in }"#, fails: true),
        PlantedLook(.family(.motion), .screen, #".animation(nil, value: x)"#, fails: true),
        PlantedLook(.family(.motion), .screen, #".motion(.quick, value: x)"#, fails: false),
        PlantedLook(.family(.motion), .file("PrestoCVNext/DesignSystem/Motion.swift"), #".easeInOut(duration: 0.2)"#, fails: false),
        PlantedLook(.family(.surface), .screen, #".shadow(radius: 3)"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".buttonStyle(.glassProminent)"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".background(.regularMaterial, in: Circle())"#, fails: true),
        PlantedLook(.family(.surface), .screen, #"Capsule()"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".clipShape(.capsule)"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".controlSize(.large)"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".buttonBorderShape(.capsule)"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".listRowBackground(Color.clear)"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".listRowInsets(EdgeInsets())"#, fails: true),
        PlantedLook(.family(.surface), .screen, #"LinearGradient(colors: [], startPoint: .top, endPoint: .bottom)"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".toolbarBackground(.visible, for: .navigationBar)"#, fails: true),
        PlantedLook(.family(.surface), .screen, #"Gradient(colors: [])"#, fails: true),
        PlantedLook(.family(.surface), .screen, #"EllipticalGradient(colors: [])"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".background(.linearGradient(colors: [.statusProblem, .statusCaution], startPoint: .top, endPoint: .bottom))"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".environment(\.controlSize, .small)"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".environment(\.defaultMinListRowHeight, Spacing.large)"#, fails: true),
        PlantedLook(.family(.surface), .screen, #".pageShadow()"#, fails: false),
        PlantedLook(.family(.surface), .screen, #".prominentBarButton()"#, fails: false),
        PlantedLook(.family(.surface), .screen, #"RoundedRectangle(cornerRadius: CornerRadius.box)"#, fails: false),
        PlantedLook(.family(.surface), .screen, #".clipShape(Rectangle())"#, fails: false),
        PlantedLook(.family(.surface), .screen, #".background(.bar)"#, fails: false),
        PlantedLook(.family(.surface), .screen, #".background(.background)"#, fails: false),
        PlantedLook(.family(.control), .screen, #".pickerStyle(.menu)"#, fails: true),
        PlantedLook(.family(.control), .screen, #".buttonStyle(.plain)"#, fails: true),
        PlantedLook(.family(.control), .screen, #".buttonStyle(.bordered)"#, fails: true),
        PlantedLook(.family(.control), .screen, #".labelStyle(.titleAndIcon)"#, fails: true),
        PlantedLook(.family(.control), .screen, #".listStyle(.plain)"#, fails: true),
        PlantedLook(.family(.control), .screen, #".toggleStyle(.switch)"#, fails: true),
        PlantedLook(.family(.control), .screen, #".formStyle(.columns)"#, fails: true),
        PlantedLook(.family(.control), .screen, #".navigationSplitViewStyle(.prominentDetail)"#, fails: true),
        PlantedLook(.family(.control), .screen, #"let style = PlainButtonStyle()"#, fails: true),
        PlantedLook(.family(.control), .screen, #".formStyle(.grouped)"#, fails: false),
        PlantedLook(.family(.control), .screen, #".navigationSplitViewStyle(.balanced)"#, fails: false),
        PlantedLook(.family(.control), .screen, #".foregroundStyle(.secondary)"#, fails: false),
        PlantedLook(.family(.control), .screen, #".footerTextStyle()"#, fails: false),
        PlantedLook(.family(.textSize), .screen, #"if textSize.isAccessibilitySize {"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"if textSize >= .accessibility1 {"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"sizeCategory.isAccessibilityCategory ? 1 : 2"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"category == .accessibilityLarge"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"@Environment(\.dynamicTypeSize) private var textSize"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"@Environment(\.sizeCategory) private var category"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"func isDense(_ size: DynamicTypeSize) -> Bool {"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"AnyLayout(VStackLayout())"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"ViewThatFits { wide; narrow }"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"if textSize >= .large {"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"if size > .xxLarge {"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"let size = values.dynamicTypeSize"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"switch view.traitCollection.preferredContentSizeCategory {"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"let height = UIFontMetrics.default.scaledValue(for: base)"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"@ScaledMetric private var unit = Spacing.medium"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"if sizeCategory == .large {"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"if textSize > .large {"#, fails: true),
        PlantedLook(.family(.textSize), .screen, #"LookTile.minimumWidth(at: textSize)"#, fails: false),
        PlantedLook(.family(.textSize), .screen, #".accessibilityLabel(Text("a"))"#, fails: false),
        PlantedLook(.family(.textSize), .screen, #".accessibilityAddTraits(.isSelected)"#, fails: false),
        PlantedLook(.family(.textSize), .screen, #"if controlSize == .large {"#, fails: false),
        PlantedLook(.family(.textSize), .screen, #"if count >= limit {"#, fails: false),
        PlantedLook(.family(.textSize), .screen, #"let sizes: Published<CVTextSize>"#, fails: false),
        PlantedLook(.family(.textSize), .screen, #"let path: KeyPath<Look, TextSize>"#, fails: false),
        PlantedLook(.family(.textSize), .screen, #"if look.textSize == .compact {"#, fails: false),
        PlantedLook(.family(.clamp), .screen, #".lineLimit(2)"#, fails: true),
        PlantedLook(.family(.clamp), .screen, #".dynamicTypeSize(...DynamicTypeSize.xxxLarge)"#, fails: true),
        PlantedLook(.family(.clamp), .screen, #".minimumScaleFactor(0.5)"#, fails: true),
        PlantedLook(.family(.clamp), .screen, #".environment(\.dynamicTypeSize, .large)"#, fails: true),
        PlantedLook(.family(.clamp), .screen, #".lineLimit(nil)"#, fails: true),
        PlantedLook(.family(.clamp), .screen, #".fixedSize(horizontal: false, vertical: true)"#, fails: false),
        PlantedLook(.family(.symbol), .screen, #"Image(systemName: "plus")"#, fails: true),
        PlantedLook(.family(.symbol), .screen, #"Label("a", systemImage: "trash")"#, fails: true),
        PlantedLook(.family(.symbol), .screen, #"Image(systemName: name)"#, fails: true),
        PlantedLook(.family(.symbol), .screen, #"init(_ title: LocalizedStringKey, systemImage: String)"#, fails: true),
        PlantedLook(
            .family(.symbol), .platform, #"NSImage(systemSymbolName: name, accessibilityDescription: nil)"#, fails: true
        ),
        PlantedLook(.family(.symbol), .folder, #"Image(systemName: "plus")"#, fails: true),
        PlantedLook(.family(.symbol), .screen, #"Image(symbol: .add)"#, fails: false),
        PlantedLook(.family(.symbol), .screen, #"Label("a", symbol: .delete)"#, fails: false),
        PlantedLook(.family(.symbol), .screen, #"Button("a", symbol: .moveUp) {}"#, fails: false),
        // The paths are written out, so that a wrong path in LookRules fails these samples.
        PlantedLook(
            .family(.symbol), .file("PrestoCVNext/DesignSystem/Symbols.swift"), #"self.init(systemName: symbol.name)"#,
            fails: false
        ),
        PlantedLook(
            .family(.type), .file("PrestoCVNext/DesignSystem/Glyph.swift"), #".font(.system(size: points))"#,
            fails: false
        ),
        PlantedLook(.family(.type), .file("PrestoCVNext/DesignSystem/Glyph.swift"), #".font(.headline)"#, fails: true),
        PlantedLook(.family(.type), .folder, #".font(.system(size: points))"#, fails: true),
        PlantedLook(.typeFollowsTheTextSize, .file("PrestoCVNext/DesignSystem/Typography.swift"), #"static var lead: Font { .custom("Serif", fixedSize: 17) }"#, fails: true),
        PlantedLook(.typeFollowsTheTextSize, .file("PrestoCVNext/DesignSystem/Typography.swift"), #"static var lead: Font { Font(base) }"#, fails: true),
        PlantedLook(.typeFollowsTheTextSize, .file("PrestoCVNext/DesignSystem/Typography.swift"), #"static let base = UIFont.preferredFont(forTextStyle: .body)"#, fails: true),
        PlantedLook(.typeFollowsTheTextSize, .file("PrestoCVNext/DesignSystem/Typography.swift"), #"static var lead: Font { .custom("Serif", size: 17, relativeTo: .body) }"#, fails: false),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Badge: View {
            let tint: Color
            }
            """#, fails: true),
        PlantedLook(.componentTakesRoles, .folder, #"""
            extension View {
            func card(radius: CGFloat) -> some View {
            self
            }
            }
            """#, fails: true),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Badge: View {
            init(symbol: Symbol, fill: some ShapeStyle) {
            }
            }
            """#, fails: true),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Badge: View {
            private var count = 0
            init(tint: Color) {
            }
            }
            """#, fails: true),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Badge: View {
            var body: some View {
            EmptyView()
            }
            }
            extension Badge {
            func tinted(_ tint: Color) -> some View {
            self
            }
            }
            """#, fails: true),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Badge: View {
            init(pause: TimeInterval) {
            }
            }
            """#, fails: true),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Badge: View {
            init(outline: some Shape) {
            }
            }
            """#, fails: true),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Badge: View {
            @ScaledMetric private var points: CGFloat
            }
            """#, fails: false),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Badge: View {
            init(_ symbol: Symbol, size: Size) {
            }
            }
            """#, fails: false),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Margins {
            let leading: CGFloat?
            }
            """#, fails: false),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Field: View {
            init(refreshed: Int = 0) {
            }
            }
            """#, fails: false),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Badge: View {
            init(title: String) {
            }
            }
            """#, fails: false),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Empty: View {
            init(symbol: String, title: LocalizedStringResource) {
            }
            }
            """#, fails: true),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Empty: View {
            init(imageName: String) {
            }
            }
            """#, fails: true),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Empty: View {
            init(_ title: LocalizedStringKey, systemImage name: String) {
            }
            }
            """#, fails: true),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Empty: View {
            let icon: String?
            }
            """#, fails: true),
        PlantedLook(.componentTakesRoles, .folder, #"""
            struct Empty: View {
            init(symbol: Symbol, title: LocalizedStringResource) {
            }
            }
            """#, fails: false),
        PlantedLook(.lookType, .screen, #"struct PressStyle: ButtonStyle {"#, fails: true),
        PlantedLook(.lookType, .screen, #"struct Wave: Shape {"#, fails: true),
        PlantedLook(.lookType, .screen, #"struct Flow: Layout {"#, fails: true),
        PlantedLook(.lookType, .screen, #"struct Bar: ProgressViewStyle {"#, fails: true),
        PlantedLook(.lookType, .screen, #"struct Fade: Transition {"#, fails: true),
        PlantedLook(.lookType, .screen, #"protocol Themed: ShapeStyle {"#, fails: true),
        PlantedLook(.lookType, .screen, #"private struct Shaken: ViewModifier {"#, fails: false),
        PlantedLook(.lookType, .folder, #"private struct OpenWidthAsUnlimited: Layout {"#, fails: false),
        PlantedLook(.family(.systemControl), .screen, #"Button("a") { go() }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"Button.init("a") { go() }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"let b: Button<Text>"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"typealias Tap = Button"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"SwiftUI.Button("a") { go() }"#, fails: true),
        PlantedLook(
            .family(.systemControl), .screen,
            #"NavigationLink { Detail() } label: { Text("a") }"#,
            fails: true
        ),
        PlantedLook(.family(.systemControl), .screen, #"Toggle(isOn: $on) { Text("a") }"#, fails: true),
        PlantedLook(
            .family(.systemControl), .screen,
            #"Picker(selection: $x) { Text("a") } label: { Text("b") }"#,
            fails: true
        ),
        PlantedLook(.family(.systemControl), .screen, #"Menu("a") { Button("b") { } }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"Link("a", destination: url)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"TextField("a", text: $t)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"TextEditor(text: $t)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"DisclosureGroup("a") { Text("b") }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #".sheet(isPresented: $on) { Button("a") { } }"#, fails: true),
        PlantedLook(
            .family(.systemControl), .screen,
            #".safeAreaInset(edge: .bottom) { Button("a") { } }"#,
            fails: true
        ),
        PlantedLook(.family(.systemControl), .screen, #".overlay { Button("a") { } }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #".toolbar(content: { Button("a") { } })"#, fails: true),
        PlantedLook(
            .family(.systemControl), .screen,
            #"Menu { Button("a") { } } label: { Button("b") { } }"#,
            fails: true
        ),
        PlantedLook(.family(.systemControl), .screen, #"private var save: some View { Button("a") { } }"#, fails: true),
        PlantedLook(
            .family(.systemControl), .screen,
            #"struct Wrapper: View { var body: some View { Button("a") { } } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            var body: some View { VStack { save }.toolbar { save } }
            private var save: some View { Button("a") { } }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            var body: some View { Text("a").toolbar { save } }
            var save: some View { Button("a") { } }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            var body: some View { Wrapper() }
            private struct Wrapper: View { var body: some View { Button("a") { } } }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            private var first: some View { second }
            private var second: some View { Group { first; Button("a") { } } }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".toolbar { ToolbarItem { Glyph(.add).popover(isPresented: $on) { Toggle("a", isOn: $x) } } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            var body: some View { Text("a").toolbar { ToolbarItem { more } } }
            private var more: some View { Glyph(.add).sheet(isPresented: $on) { Button("a") { } } }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".swipeActions { Glyph(.add).fullScreenCover(isPresented: $on) { Button("a") { } } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".toolbar { ToolbarItem { Glyph(.add).inspector(isPresented: $on) { Button("a") { } } } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".contextMenu { Glyph(.add).navigationDestination(isPresented: $on) { Button("a") { } } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".toolbar { ToolbarItem { Glyph(.add).popover(isPresented: $on, content: { Button("a") { } }) } }"#,
            fails: true
        ),
        PlantedLook(.family(.systemControl), .screen, #".safeAreaBar(edge: .bottom) { Button("a") { } }"#, fails: true),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            var body: some View { ForEach(rows, content: row).toolbar { row(first) } }
            private func row(_ i: Item) -> some View { Button(i.name) { } }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            var body: some View { VStack { on ? save : nil }.toolbar { save } }
            private var save: some View { Button("a") { } }
            """#,
            fails: true
        ),
        PlantedLook(.family(.systemControl), .screen, #"if let alert { Button("a") { } }"#, fails: true),
        PlantedLook(
            .family(.systemControl), .screen,
            #"switch model.alert { case .some: Button("a") { } }"#,
            fails: true
        ),
        // `alert` is a place only before `(`: the word `switch` of the condition is held by a place with a lone closure
        PlantedLook(
            .family(.systemControl), .screen,
            #"switch model.toolbar { case .some: Button("a") { } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            if route == .sheet {
                Text("a")
            } else if route == .alert {
                Button("a") { }
            }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            if route == .sheet
                || route == .confirmationDialog {
                Button("a") { }
            }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            if route == .sheet {
                Text("a")
            } else if route == .toolbar {
                Button("a") { }
            }
            """#,
            fails: true
        ),
        // The statement of a place word starts after the last brace of its line, a closing one too
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            if a { Text("x") } else if route == .toolbar {
                Button("a") { }
            }
            """#,
            fails: true
        ),
        // `alert`, as `confirmationDialog`, is a place only before `(`
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            if route == .sheet
                || route == .alert {
                Button("a") { }
            }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"private func contextMenu<V: View>(@ViewBuilder _ c: () -> V) -> some View { c() }"#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"PhotosUI.PhotosPicker(selection: $p) { Text("a") }"#,
            fails: true
        ),
        PlantedLook(.family(.systemControl), .screen, #"StoreKit.ProductView(id: "x")"#, fails: true),
        PlantedLook(
            .family(.systemControl), .screen,
            #"OutlineGroup(items, children: \.children) { Text($0.name) }"#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"#Preview { Form { Toggle(isOn: .constant(true)) { Text("a") } } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .file("PrestoCVNext/Widgets/Planted.swift"),
            #"Button("a") { }"#,
            fails: true
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".toolbar { ToolbarItem(placement: .primaryAction) { Button("a") { } } }"#,
            fails: false
        ),
        PlantedLook(.family(.systemControl), .screen, #"toolbar { Button("a") { } }"#, fails: false),
        PlantedLook(
            .family(.systemControl), .screen,
            #"ToolbarItemGroup(placement: .keyboard) { Button("a") { } }"#,
            fails: false
        ),
        PlantedLook(.family(.systemControl), .screen, #".swipeActions { Button("a") { } }"#, fails: false),
        PlantedLook(.family(.systemControl), .screen, #".contextMenu { Button("a") { } }"#, fails: false),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            .alert(Text("t"), isPresented: $on) { TextField("a", text: $t); Button("b") { } } message: { Text("m") }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".alert(Text("t"), isPresented: $on, actions: { Button("b") { } })"#,
            fails: false
        ),
        // Spaces may stand between `alert` and its `(`
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            content.alert ("a", isPresented: $on) {
                Button("a") { }
            }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".confirmationDialog(Text("t"), isPresented: $on) { Button("a", role: .destructive) { } }"#,
            fails: false
        ),
        PlantedLook(.family(.systemControl), .screen, #".accessibilityActions { Button("a") { } }"#, fails: false),
        PlantedLook(
            .family(.systemControl), .screen,
            #".toolbar { Menu { Picker(selection: $x) { Text("a") } label: { Text("b") } } label: { Text("c") } }"#,
            fails: false
        ),
        PlantedLook(.family(.systemControl), .screen, #"let role: ButtonRole = .cancel"#, fails: false),
        PlantedLook(.family(.systemControl), .screen, #"LinkRow("a", hint: "b", destination: url)"#, fails: false),
        PlantedLook(.family(.systemControl), .screen, #"import SwiftUI"#, fails: false),
        PlantedLook(.family(.systemControl), .screen, #"// Button("a") { }"#, fails: false),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            var body: some View { Text("a").toolbar { ToolbarItem { save } } }
            private var save: some View { Button("a") { } }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            var body: some View { Text("a").contextMenu { item(a) }.swipeActions { swipe(a) } }
            private func item(_ a: RowAction) -> some View { Button("a") { } }
            private func swipe(_ a: RowAction) -> some View { item(a).tint(.accentColor) }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            extension View { func editItem() -> some View { toolbar { ToolbarItem { EditItem() } } } }
            private struct EditItem: View { var body: some View { EditButton() } }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".commands { CommandMenu("a") { Button("b") { } } }"#,
            fails: false
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".commands { CommandGroup(replacing: .help) { Button("a") { } } }"#,
            fails: false
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".accessibilityRepresentation { Toggle("a", isOn: $x) }"#,
            fails: false
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".swipeActions { Button("a") { }.confirmationDialog(Text("t"), isPresented: $on) { Button("b") { } } }"#,
            fails: false
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".toolbar { ToolbarItem { Button("a") { }.overlay { Glyph(.selected) } } }"#,
            fails: false
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".toolbar { ToolbarItem { Glyph(.add).overlay { Button("a") { } } } }"#,
            fails: false
        ),
        PlantedLook(
            .family(.systemControl), .screen,
            #".swipeActions { Glyph(.add).background { Button("a") { } } }"#,
            fails: false
        ),
        PlantedLook(.family(.systemControl), .screen, #".searchSuggestions { Button("a") { } }"#, fails: false),
        PlantedLook(
            .family(.systemControl), .screen,
            #"""
            var body: some View { Text("a").toolbar { ToolbarItem { Self.save } } }
            private static var save: some View { Button("a") { } }
            """#,
            fails: false
        ),
        PlantedLook(.family(.systemControl), .folder, #"Button("a") { }"#, fails: false),
        PlantedLook(.family(.tapTarget), .screen, #".frame(minHeight: TapTarget.minimumHeight)"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #".contentShape(Rectangle())"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #".contentShape(.rect)"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #".onTapGesture { open() }"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #".onTapGesture(count: 2) { open() }"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #".onLongPressGesture { hold() }"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #".gesture(DragGesture())"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #".simultaneousGesture(TapGesture().onEnded { })"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #"let pinch = MagnificationGesture()"#, fails: true),
        PlantedLook(
            .family(.tapTarget), .screen,
            #"""
            ActionRow("a") { go() }
            .frame(minHeight: 60)
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.tapTarget), .screen,
            #"SwitchRow(isOn: $on) { Text("a") }.frame(minWidth: Spacing.large)"#,
            fails: true
        ),
        PlantedLook(
            .family(.tapTarget), .screen,
            #"""
            ActionRow("a") { go() }
            #if os(iOS)
            .frame(minHeight: Swatch.diameter)
            #endif
            """#,
            fails: true
        ),
        PlantedLook(.family(.tapTarget), .screen, #".accessibilityAddTraits(.isButton)"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #".accessibilityAddTraits([.isButton, .isSelected])"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #"ActionRow("a") { go() }"#, fails: false),
        PlantedLook(.family(.tapTarget), .screen, #".accessibilityAddTraits(.isHeader)"#, fails: false),
        PlantedLook(.family(.tapTarget), .screen, #"VStack { }.frame(minHeight: proxy.size.height)"#, fails: false),
        PlantedLook(
            .family(.tapTarget), .screen,
            #"Circle().frame(minWidth: Swatch.diameter, minHeight: Swatch.diameter)"#,
            fails: false
        ),
        PlantedLook(.family(.tapTarget), .screen, #".allowsHitTesting(false)"#, fails: false),
        PlantedLook(.family(.tapTarget), .screen, #".onSubmit { go() }"#, fails: false),
        PlantedLook(.family(.tapTarget), .screen, #"// .contentShape(Rectangle())"#, fails: false),
        PlantedLook(.family(.tapTarget), .folder, #".frame(minHeight: TapTarget.minimumHeight)"#, fails: false),
        PlantedLook(.family(.tapTarget), .folder, #".contentShape(Rectangle())"#, fails: false),
        PlantedLook(
            .family(.label), .screen,
            #"Button { go() } label: { HStack { Text("a"); Spacer() } }"#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Image(symbol: .add) }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"Button { go() } label: { Text("a").frame(maxWidth: .infinity) }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"NavigationLink { Detail() } label: { VStack(alignment: .leading) { Text("a"); Text("b") } }"#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"Toggle(isOn: $on) { Text("a").padding(Spacing.small) }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"Menu { Button("a") {} } label: { Text("a").contentShape(Rectangle()) }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"DisclosureGroup(isExpanded: $open) { Text("a") } label: { Circle() }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"Link(destination: url) { RoundedRectangle(cornerRadius: CornerRadius.box) }"#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { HStack { Text("a") } }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"SwitchRow(isOn: $on) { Text("a").background(.bar) }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go) { row }
            var row: some View { ZStack { Text("a") } }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go) { Badge() }
            struct Badge: View {
            """#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Text("a") + Text("b") }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"Button(action: go) { NameAndValue { Text("a") } value: { Text("b") } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go, label: rowLabel)
            func rowLabel() -> some View { HStack { Text("a") } }
            """#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"Button.init(action: go) { HStack { Text("a") } }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"Button<Text>(action: go) { Text("a").padding(Spacing.small) }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go) { content }
            let content = HStack { Text("a") }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go) { self.row }
            var row: some View { ZStack { Text("a") } }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go, label: self.rowLabel)
            func rowLabel() -> some View { HStack { Text("a") } }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go, label: Self.rowLabel)
            static func rowLabel() -> some View { HStack { Text("a") } }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            ActionRow(action: go) { Parts.title }
            enum Parts {
            static var title: some View { HStack { Text("a") } }
            }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go, label: content)
            let content: () -> Content
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            ActionRow(action: go) { content }
            let content: Content
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            ActionRow(action: go) { content() }
            let content: () -> Content
            """#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { content }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { item.rowLabel }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"""
            ActionRow(action: go) { item.rowLabel }
            var rowLabel: some View { HStack { Text("a") } }
            """#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text(name); Text(value) }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Glyph(.document); Text("a") }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"ActionRow(action: go) { ForEach(parts, id: \.self) { Text($0) } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"ActionRow(action: go) { Text("a").overlay { Glyph(.selected) } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"ActionRow(action: go) { Text("a").background { Text("b") } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"ActionRow(action: go) { Text("a").border(Color.secondary) }"#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text("a").opacity(0.5) }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"ActionRow(action: go) { Text("a").containerRelativeFrame(.horizontal) }"#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text("a").safeAreaPadding() }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text("a").scenePadding() }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text("a").fixedSize() }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text("a").layoutPriority(1) }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"ActionRow(action: go) { Text("a").position(x: 0, y: 0) }"#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text("a").mask { Text("b") } }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text("a").badge(2) }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"ActionRow(action: go) { Text("a").aspectRatio(1, contentMode: .fit) }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"ActionRow(action: go) { Text("a").cornerRadius(CornerRadius.box) }"#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text("a").clipped() }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text("a").hidden() }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text("a").scaledToFit() }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"ActionRow(action: go) { Text("a").scaledToFill() }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"ActionRow(action: go) { Text("a").alignmentGuide(.leading) { $0.width } }"#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"Button(intent: Refresh()) { HStack { Text("a") } }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"Stepper { HStack { Text("a") } } onIncrement: { up() } onDecrement: { down() }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"Slider(value: $v) { HStack { Text("a") } } onEditingChanged: { _ in }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"Toggle(isOn: on, intent: Flip()) { HStack { Text("a") } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"Button(action: go) { Text("\(Text("a").font(.lead)) \(Text("b"))") }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"Button(action: go) { InlineNotice(actions: []) { Text("a") } }"#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"Button("a", action: go)"#, fails: false),
        PlantedLook(.family(.label), .screen, #"Button("a", symbol: .add) { go() }"#, fails: false),
        PlantedLook(.family(.label), .screen, #"Button { go() } label: { Label("a", symbol: .copy) }"#, fails: false),
        PlantedLook(
            .family(.label), .screen,
            #"Button(action: go) { if busy { ProgressView() } else { Text("a") } }"#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"NavigationLink { VStack { Text("x") } } label: { Text("a") }"#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"ActionRow(action: buy) { NameAndValue { Text(name) } value: { "#
                + #"Text(verbatim: price).figure().foregroundStyle(.secondary) } }"#,
            fails: false
        ),
        PlantedLook(.family(.label), .screen, #"Toggle(isOn: $on) { WholeWordsText("a") }"#, fails: false),
        PlantedLook(.family(.label), .screen, #"HStack"#, fails: false),
        PlantedLook(.family(.label), .screen, #"Button(role: .cancel) { stack.removeAll() }"#, fails: false),
        PlantedLook(
            .family(.label), .screen,
            #"Button(action: go) { Text("a").foregroundStyle(Color.secondary) }"#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go) { Label("a", symbol: .share) }
            private var share: some View { HStack { } }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go) { Label("a", symbol: .export) }
            func export() { }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go) { row }
            var row: some View { Text(name.padding(toLength: 8, withPad: " ", startingAt: 0)) }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            ActionRow(action: go) { Text("a")
            .foregroundStyle(Color.secondary) }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"Button(action: go) { Text("a").accessibilityLabel(Text("b")) }"#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            Button(action: go, label: rowLabel)
            func rowLabel() -> some View { Text("a") }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"ActionRow(action: go) { InlineNotice(actions: []) { Text("a") } }"#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            ActionRow(action: go) { title }
            var title: some View { Text("a") }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            ActionRow(action: go) { title.foregroundStyle(Color.secondary) }
            var title: some View { Text("a") }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            ActionRow(action: go) { item.rowLabel }
            var rowLabel: some View { Text("a") }
            """#,
            fails: false
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            ActionRow(action: go) { priceLabel(for: tip) }
            func priceLabel(for tip: Tip) -> some View { Text(tip.price) }
            """#,
            fails: false
        ),
        PlantedLook(.family(.label), .folder, #"Button(action: action) { HStack { label; Spacer() } }"#, fails: false),
        // Each word of the lists of the families tapTarget, label and systemControl, with a sample that only that word
        // catches (a place word with a sample that only it lets pass).
        PlantedLook(.family(.tapTarget), .screen, #"Text("a").highPriorityGesture(tap)"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #"Text("a").simultaneousGesture(tap)"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #"Text("a").gesture(drag)"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #"let tap = TapGesture()"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #"let drag = DragGesture()"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #"let press = LongPressGesture()"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #"let tap = SpatialTapGesture()"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #"let pinch = MagnifyGesture()"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #"let turn = RotateGesture()"#, fails: true),
        PlantedLook(.family(.tapTarget), .screen, #"let turn = RotationGesture()"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { ZStack { Text("a") } }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Spacer() }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { LazyHStack { Text("a") } }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { LazyVStack { Text("a") } }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"Button(action: go) { LazyVGrid(columns: columns) { Text("a") } }"#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"Button(action: go) { LazyHGrid(rows: rows) { Text("a") } }"#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Grid { Text("a") } }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { GridRow { Text("a") } }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { ViewThatFits { Text("a") } }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { AnyLayout(stack) { Text("a") } }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { HStackLayout { Text("a") } }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { VStackLayout { Text("a") } }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Divider() }"#, fails: true),
        PlantedLook(
            .family(.label), .screen,
            #"Button(action: go) { UnevenRoundedRectangle(cornerRadii: radii) }"#,
            fails: true
        ),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Capsule() }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Ellipse() }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Text("a").clipShape(shape) }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Text("a").offset(x: gap) }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"Menu("a") { }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"ShareLink(item: url)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"PasteButton(payloadType: String.self) { _ in }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"EditButton()"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"RenameButton()"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"Stepper(value: $n) { Text("a") }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"Slider(value: $v)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"DatePicker("a", selection: $d)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"MultiDatePicker("a", selection: $d)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"ColorPicker("a", selection: $c)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"SecureField("a", text: $t)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"LabeledContent("a", value: v)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"ControlGroup { }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"SettingsLink()"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"HelpLink { }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"NewDocumentButton()"#, fails: true),
        PlantedLook(
            .family(.systemControl), .screen,
            #"SignInWithAppleButton(.signIn) { _ in } onCompletion: { _ in }"#,
            fails: true
        ),
        PlantedLook(.family(.systemControl), .screen, #"StoreView(ids: ids)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"SubscriptionStoreView(groupID: id)"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #".toolbarTitleMenu { Button("a") { go() } }"#, fails: false),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Rectangle() }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Text("a").contentShape(.rect) }"#, fails: true),
        PlantedLook(.family(.label), .screen, #"Button(action: go) { Text("a") + WholeWordsText("b") }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #".commands { Button("a") { } }"#, fails: false),
        PlantedLook(.family(.systemControl), .screen, #"CommandMenu("a") { Button("b") { } }"#, fails: false),
        PlantedLook(.family(.systemControl), .screen, #"CommandGroup(after: .help) { Button("a") { } }"#, fails: false),
        PlantedLook(
            .family(.systemControl), .screen,
            #".confirmationDialog(Text("t"), isPresented: $on, actions: { Button("a") { } })"#,
            fails: false
        ),
        // A word after a dot is not the type that is a place, so the control in its closure stands in a page.
        PlantedLook(.family(.systemControl), .screen, #"items.Menu { Button("a") { } }"#, fails: true),
        PlantedLook(.family(.systemControl), .screen, #"items.CommandMenu("a") { Button("b") { } }"#, fails: true),
        PlantedLook(
            .family(.systemControl), .screen,
            #"items.CommandGroup(after: .help) { Button("a") { } }"#,
            fails: true
        ),
        // One reader of the view types of a file, `LookStructure.viewTypes(in:)`: a class that conforms to `View` and a
        // `ViewModifier` declared in a screen, and a class of the folder that holds a control.
        PlantedLook(
            .family(.label), .screen,
            #"""
            var body: some View {
                Button { go() } label: {
                    Tag()
                }
            }
            final class Tag: View {
                var body: some View { Text("a") }
            }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.label), .screen,
            #"""
            var body: some View {
                Button { go() } label: {
                    Text("a").modifier(Press())
                }
            }
            struct Press: ViewModifier {
                func body(content: Content) -> some View { content }
            }
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.tapTarget), .screen,
            #"""
            PlantedPress()
                .frame(minHeight: size)
            """#,
            fails: true,
            beside: [
                "PrestoCVNext/DesignSystem/PlantedPress.swift": #"""
                    final class PlantedPress: View {
                        var body: some View {
                            Button("a") { }
                        }
                    }
                    """#,
            ]
        ),
        // A generic constraint in a `where` clause is no conformance: a type of the folder whose `where` clause names
        // `View` is no view, read by its own declaration and through an extension of it, which the reader of the view
        // types decides (`LookStructure.viewTypes(in:)`).
        PlantedLook(
            .componentTakesRoles, .folder,
            #"""
            struct Planted<T>: Equatable where T: View {
                let tint: Color
            }
            """#,
            fails: false
        ),
        PlantedLook(
            .componentTakesRoles, .folder,
            #"""
            struct Planted<T>: Equatable where T: View {
            }
            extension Planted {
                init(tint: Color) {
                }
            }
            """#,
            fails: false
        ),
        // The `where` clause still bounds a parameter of a component: a fill bound to `ShapeStyle` there is a raw look.
        PlantedLook(
            .componentTakesRoles, .folder,
            #"""
            struct Planted<Fill>: View where Fill: ShapeStyle {
                init(fill: Fill) {
                }
            }
            """#,
            fails: true
        ),
        // The set of pieces that take a tap is read until it stops growing: a piece written on a piece that takes a
        // tap takes one too, and a name in a comment or a string, or inside a longer name, is no call.
        PlantedLook(
            .family(.tapTarget), .screen,
            #"""
            PageRow(title: title, line: nil, level: nil, action: open)
                .frame(minHeight: Spacing.large)
            """#,
            fails: true
        ),
        PlantedLook(
            .family(.tapTarget), .screen,
            #"""
            PlantedStack()
                .frame(minHeight: size)
            """#,
            fails: true,
            beside: [
                "PrestoCVNext/DesignSystem/PlantedStack.swift": #"""
                    struct PlantedStack: View {
                        var body: some View {
                            PlantedRowOnRow()
                        }
                    }
                    """#,
                "PrestoCVNext/DesignSystem/PlantedRowOnRow.swift": #"""
                    struct PlantedRowOnRow: View {
                        var body: some View {
                            ActionRow { } label: { Text("a") }
                        }
                    }
                    """#,
            ]
        ),
        PlantedLook(
            .family(.tapTarget), .screen,
            #"""
            PlantedQuiet()
                .frame(minHeight: size)
            """#,
            fails: false,
            beside: [
                "PrestoCVNext/DesignSystem/PlantedQuiet.swift": #"""
                    struct PlantedQuiet: View {
                        var body: some View {
                            // ActionRow {
                            QuietActionRow()
                            Text("ActionRow(")
                        }
                    }
                    """#,
            ]
        ),
        PlantedLook(
            .family(.tapTarget), .screen,
            #"""
            Text("PageRow") // PageRow
                .frame(minHeight: size)
            """#,
            fails: false
        ),
        // The set starts empty, so a folder file that holds no control and calls only its own view gives it nothing.
        PlantedLook(
            .family(.tapTarget), .screen,
            #"""
            PlantedSelf()
                .frame(minHeight: size)
            """#,
            fails: false,
            beside: [
                "PrestoCVNext/DesignSystem/PlantedSelf.swift": #"""
                    struct PlantedSelf: View {
                        var body: some View {
                            Text("a")
                        }
                    }

                    extension View {
                        func marked() -> some View {
                            overlay { PlantedSelf() }
                        }
                    }
                    """#,
            ]
        ),
    ]
}

/// A screen of one line, planted as `PrestoCVNext/Features/Planted.swift`, and the one message the comparison gives for
/// it: the first failure of its family, word for word as SPEC.md writes it.
struct PlantedMessage: Sendable, CustomStringConvertible {
    let source: String
    let message: String

    init(_ source: String, _ message: String) {
        self.source = source
        self.message = message
    }

    var description: String { source }

    static let samples: [PlantedMessage] = [
        PlantedMessage(#"Button("a") { }"#, """
            `PrestoCVNext/Features/Planted.swift:1`: `Button` in a page: `Button("a") { }`. In a page you write no \
            system control: a row, a button, a switch, a menu and a field come from the folder. You write Button only \
            in a bar, a menu, a swipe action or a dialog. docs/design/design-system.md, "Use a component, never build \
            one in a screen", says which component to take. If none fits, add the component, or a case of one, to \
            PrestoCVNext/DesignSystem in this pull request, with this screen as its first user. If the control stands \
            in a member that only a bar, a menu, a swipe action or a dialog uses: the member must be a computed \
            property or a function, used by its bare name, and its name must be the only one of that name in the file.
            """),
        PlantedMessage(#"private func contextMenu<V: View>(@ViewBuilder _ c: () -> V) -> some View { c() }"#, """
            `PrestoCVNext/Features/Planted.swift:1`: `contextMenu` is declared in a screen and has the name of a place \
            where the system draws controls: `private func contextMenu<V: View>(@ViewBuilder _ c: () -> V) -> some \
            View { c() }`. Give it another name: the check reads that word as the system's call.
            """),
        PlantedMessage(#"Text("a").onTapGesture { open() }"#, """
            `PrestoCVNext/Features/Planted.swift:1`: a tap target built in a screen: `Text("a").onTapGesture { open() \
            }`. A row, a button and any piece that takes a tap comes from PrestoCVNext/DesignSystem: \
            docs/design/design-system.md, "Use a component, never build one in a screen", says which one. If none \
            fits, add the component, or a case of one, to the folder in this pull request, with this screen as its \
            first user.
            """),
        PlantedMessage(#"ActionRow(action: go) { HStack { Text("a") } }"#, """
            `PrestoCVNext/Features/Planted.swift:1`: the label of `ActionRow` is built in a screen: `ActionRow(action: \
            go) { HStack { Text("a") } }`. A label is words (Text, WholeWordsText), words with a symbol (Label), or \
            one view of PrestoCVNext/DesignSystem. Use a row or a button of the folder \
            (docs/design/design-system.md, "Use a component, never build one in a screen"), or add one with this \
            screen as its first user.
            """),
        PlantedMessage(#"ActionRow(action: go) { Text(name); Text(value) }"#, """
            `PrestoCVNext/Features/Planted.swift:1`: the label of `ActionRow` holds `2` views: `ActionRow(action: go) \
            { Text(name); Text(value) }`. A label is one view: words, words with a symbol, or one view of \
            PrestoCVNext/DesignSystem. Two views side by side are a row built in a screen: use NameAndValue inside \
            the label of a row of the folder, or add the component.
            """),
        PlantedMessage(#"ActionRow(action: go) { content }"#, """
            `PrestoCVNext/Features/Planted.swift:1`: the label of `ActionRow` is `content`, and this file gives \
            `content` no body to read: `ActionRow(action: go) { content }`. A label that comes from a stored \
            property, a parameter or another file cannot be read. Write the label as words, or as a computed property \
            or a function of this file. A screen declares no wrapper around a row or a button of \
            PrestoCVNext/DesignSystem: take the component itself.
            """),
        PlantedMessage(#"let dense = textSize.isAccessibilitySize"#, """
            `PrestoCVNext/Features/Planted.swift:1`: a screen reads the text size, switches a layout by it, or scales \
            a measure by it: `let dense = textSize.isAccessibilitySize`. The switch between side by side and stacked, \
            and a measure that grows with the text, belong to a component: use SideBySide, NameAndValue, \
            sheetDetents(), Glyph or a row of PrestoCVNext/DesignSystem.
            """),
    ]
}

// MARK: - The target branch's pending list

@Suite("The target branch's pending look exceptions")
struct TargetBranchLookPendingTests {
    /// A repository of one commit on `main`, holding `contents` at the path of the pending file when it is not nil.
    private static func repository(holding contents: String?) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("look-pending-\(UUID().uuidString)")
        let path = contents == nil ? "other.txt" : LookPendingFile.path
        let url = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (contents ?? "x").write(to: url, atomically: true, encoding: .utf8)
        for arguments in [["init", "-q", "-b", "main"], ["add", "."],
                          ["-c", "user.name=test", "-c", "user.email=test@example.invalid", "commit", "-q", "-m", "one"]] {
            #expect(TargetBranch.git(arguments, in: folder) != nil, "git \(arguments) failed")
        }
        return folder
    }

    @Test("The pending file of the ref is read from the ref")
    func readsTheFile() throws {
        let folder = try Self.repository(holding: #"{ "families": ["type"], "pending": [{ "file": "A.swift", "family": "type", "hits": 2, "issue": 727 }] }"#)
        defer { try? FileManager.default.removeItem(at: folder) }

        let expected = try LookPendingFile.decode(#"{ "families": ["type"], "pending": [{ "file": "A.swift", "family": "type", "hits": 2, "issue": 727 }] }"#)
        #expect(try TargetBranch.lookPending(ref: "main", in: folder) == .file(expected))
    }

    @Test("A ref the checkout lacks is told apart, so that the check fails instead of comparing with nothing")
    func missingRef() throws {
        let folder = try Self.repository(holding: #"{ "families": [], "pending": [] }"#)
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(try TargetBranch.lookPending(ref: "origin/main", in: folder) == .refMissing)
    }

    @Test("A target branch with no pending file is not compared")
    func missingFile() throws {
        let folder = try Self.repository(holding: nil)
        defer { try? FileManager.default.removeItem(at: folder) }

        #expect(try TargetBranch.lookPending(ref: "main", in: folder) == .noFile)
    }
}
