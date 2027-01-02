import Foundation
import Testing

/// A string catalog and the sources that look its keys up: what the checks that every catalog must pass run on.
struct CatalogUnderCheck: Sendable, CustomTestStringConvertible {
    let name: String
    /// Relative to the repository root.
    let catalog: String
    /// Relative to the repository root; the Swift files that git tracks under them.
    let folders: [String]
    let rules: StringRules

    var testDescription: String { name }

    /// The new app. No source of `PrestoCVApp/Sources` (presentation, composition, integration) names a catalog key
    /// (checked for step 5-15a: none looks up a text, and R13 leaves the text to the views).
    static let next = CatalogUnderCheck(
        name: "the catalog of the new app", catalog: "PrestoCVNext/Resources/Localizable.xcstrings",
        folders: ["PrestoCVNext"], rules: StringRules(
            // A format that carries only the order of its values and the punctuation, which a translation may still change.
            // A skill's level on its chip ("4/5") is two numbers and a slash in every language, and a step of a guide
            // read aloud ("1. On a computer") its number and its words.
            // Two short lines side by side, and the names of the public databases of phrases
            // with their publishers, which no translation changes (#720).
            sameInEveryLanguage: [
                "shell.numbered %@ %lld", "editor.chip.level %lld %lld", "step.numbered %lld %@",
                "corrections.action %@ %@", "readyLines.both %@ %@", "readyLines.source.esco",
                "readyLines.source.onet", "readyLines.source.rome",
                "readyLines.source.noc",
                "readyLines.source.nationalCareers", "readyLines.source.prestoCV", "readyLines.credit.onet",
                "readyLines.credit.rome", "readyLines.credit.noc",
                // The name of a typeface
                "fonts.avenir",
            ],
            // German writes "Website" and "Link" as English does, Italian and Portuguese "Link", and French "Description" and
            // "Certification". German also names the website a CV of the released app lost "Website".
            // Spanish, French and Italian say "CV" as English does; French counts pages with the English word. German names
            // the designs "Minimal" and "Modern" and the fonts "System" as English does, and French the design "Compact".
            // An alert's "OK" reads the same in all but Spanish. German, French and Italian say "Build", German and French
            // "Version", German "Support", French "Licences", and French and Italian "Open source". German names the tone
            // of a notice that went wrong "Problem", as English does, German and French the tone of a notice that
            // informs "Information", and German the name of a chip "Name".
            sameInSomeLanguages: [
                "coach.no": ["es", "es-ES", "it"],
                "editor.chip.name": ["de"],
                "editor.field.email": ["it"], "legacyImport.detail.email": ["it"],
                "editor.field.website": ["de"], "editor.field.link": ["de", "it", "pt", "pt-PT"],
                "editor.field.description": ["fr"],
                "editor.field.certification": ["fr"], "editor.section.certifications": ["fr"],
                "export.file_name": ["es", "es-ES", "fr", "it"], "export.pages %lld": ["fr"],
                "editor.entry.title.certification": ["fr"], "import.review.field.certification %lld": ["fr"],
                "corrections.title": ["fr"], "design.compact": ["fr"], "design.minimal": ["de"],
                "design.modern": ["de"], "fonts.system": ["de"],
                "import.error.ok": ["de", "fr", "it", "pt", "pt-PT"],
                // A phrase quoted under the words before it: Portuguese has the quotation marks of English
                "readyLines.answer.toCheck.phrase %@ %@": ["pt", "pt-PT"],
                // Two credits after each other: French puts a no-break space before the semicolon
                "readyLines.credits.next %@ %@": ["de", "es", "es-ES", "it", "pt", "pt-PT"],
                "legacyImport.detail.website": ["de"], "notice.tone.info": ["de", "fr"], "notice.tone.problem": ["de"],
                "settings.about.versionBuild %@ %@": ["de", "fr"],
                "settings.support.header": ["de"], "settings.licences.title": ["fr"], "settings.openSource.licences": ["fr"],
                "settings.openSource.header": ["fr", "it"],
            ],
            // The look picker names a design, fonts or a palette by the code the launch offers (LookName); the
            // composition's LookNamesTests checks that those codes and these keys are the same set. The coach's chat
            // words its questions and options by the keys the core gives (CatalogKey, CoachWords).
            dynamicKeyPrefixes: [
                "coach.flag.", "coach.language.", "coach.level.", "coach.quality.", "coach.question.", "design.",
                "fonts.", "palette.",
            ],
            // The hint of "Choose a PDF" names the system's Files app, whose name keeps its capital; the name of
            // the app's licence and the name of the store are ones no translation changes. A camera not allowed
            // points to the system's Settings app, named as the system names it in each language.
            properNamesOfKey: [
                // The licence categories and the country whose rules a qualification follows keep their capital
                "coach.flag.cqc": ["C"],
                "coach.flag.dm37-requirements": ["Italie"],
                "coach.flag.nido-qualification": ["Italia", "Italie", "Itália"],
                "coach.flag.technical-manager": ["Italie"],
                // The answer given, as its button writes it
                "readyLines.answer.no": ["No", "Non", "Não"],
                "readyLines.answer.yes": ["Sí", "Oui", "Sì", "Sim"],
                "import.error.camera": ["Impostazioni", "Configuración", "Réglages", "Ajustes", "Definições"],
                "import.error.openSettings": ["Impostazioni", "Configuración", "Réglages", "Ajustes", "Definições"],
                // The hint of LinkedIn's archive names the Files app too, and the first two steps of its guide name
                // LinkedIn's menus and its button as LinkedIn's help names them in each language
                "import.linkedin.button.hint": ["Archivos", "Fichiers", "File", "Arquivos", "Ficheiros"],
                "import.linkedin.step1": [
                    "Tu", "Impostazioni", "Privacy", "Scarica", "Yo", "Ajustes", "Privacidad", "Descarga", "Vous",
                    "Préférences", "Confidentialité", "Télécharger", "Eu", "Configurações", "Privacidade", "Baixar",
                ],
                "import.linkedin.step2": ["Richiedi", "Seleccionar", "Demander", "Solicitar"],
                "import.pdf.button.hint": ["Archivos", "Fichiers", "File", "Arquivos", "Ficheiros"],
                // The public databases of phrases and who publishes them, by their names (#720)
                "readyLines.credit.esco": ["Comisión", "Europea", "Commission", "Commissione", "Comissão", "Europeia"],
                "readyLines.credit.noc": ["Statistics", "Canada"],
                "readyLines.credit.onet": ["Labor"],
                "readyLines.credit.rome": ["France", "Travail"],
                "readyLines.source.nationalCareers": ["Careers", "Service"],
                "settings.tips.loading": ["App", "Store"],
                "settings.tips.row.hint": ["App", "Store"],
                "settings.tips.unreachable": ["App", "Store"],
                // Apple's Mail app, by its name
                "support.mail.sent": ["Mail"],
                "support.noMail": ["Mail"],
            ],
            nonKeyLiterals: [
                "native": "the code of a language level, which ProficiencyPicker words (R13)",
                "designsOwn": "the end of the accessibility identifier of the look picker's item for the design's own (LookName)",
                "kept": "the end of the accessibility identifier of the look picker's item for a kept choice (LookName)",
                "Avenir Next": "the name of a typeface, which LookCard draws a sample in",
                "com.PigLardLord.prestocv.own-copy": "the kind that marks a copy of this app's on the clipboard (OwnCopy)",
            ],
            valueTypes: [
                #"coach.progress \(chat.position) \(chat.total)"#:
                    ValueTypes(["%lld", "%lld"], "the chat's position and total are Ints"),
                #"coach.trades.also \(name)"#: ValueTypes(["%@"], "TradeRow's otherName is a String"),
                #"coach.trades.goOn \(words)"#: ValueTypes(["%@"], "TradeSearchViewModel's ownWords is a String"),
                #"coach.change.losing \(count)"#: ValueTypes(["%lld"], "CoachChangeNotice's leavesOut is an Int"),
                #"coach.change.staying \(count) \(name)"#:
                    ValueTypes(["%lld", "%@"], "CoachChangeNotice counts with an Int, and LanguageName gives a String"),
                #"coach.change.rewriting.one \(name)"#: ValueTypes(["%@"], "LanguageName gives a String"),
                #"coach.change.rewriting.several \(name)"#: ValueTypes(["%@"], "LanguageName gives a String"),
                #"coach.change.rewrite \(language)"#: ValueTypes(["%@"], "LanguageName gives a String"),
                #"coach.footnote.writeIn \(language)"#: ValueTypes(["%@"], "LanguageName gives a String"),
                #"coach.footnote.writeJob \(job) \(language)"#:
                    ValueTypes(["%@", "%@"], "CoachFootnote holds the job's name as a String, and LanguageName gives one"),
                #"coach.questionsLanguage.always \(language)"#: ValueTypes(["%@"], "LanguageName gives a String"),
                #"proposedProfile.leftOut.several \(count)"#: ValueTypes(
                    ["%lld"], "the number of sentences left out, an Int"),
                #"proposedProfile.source.answer \(String(localized: question.words))"#: ValueTypes(
                    ["%@"], "the question's words are a String"),
                #"coach.question.languageLevel \(language)"#: ValueTypes(["%@"], "CoachText's shown is a String"),
                #"coach.problem.numberOutOfRange \(first) \(last)"#:
                    ValueTypes(["%lld", "%lld"], "CoachProblem holds two Ints"),
                #"coach.problem.yearOutOfRange \(firstYear) \(lastYear)"#:
                    ValueTypes(["%@", "%@"], "the years as Strings"),
                #"coach.problem.tooManyPicks \(most)"#: ValueTypes(["%lld"], "CoachProblem holds an Int"),
                #"shell.numbered \(title) \(number)"#: ValueTypes(["%@", "%lld"], "makeCVList's numbered takes a String and an Int"),
                #"step.numbered \(number) \(Text(words))"#: ValueTypes(["%lld", "%@"], "an Int and a Text"),
                #"support.mail.subject \(version) \(build)"#: ValueTypes(["%@", "%@"], "makeSupport's subject takes the version and the build as Strings"),
                #"failed.code \(failure.rawValue)"#: ValueTypes(["%@"], "CompositionFailure's raw value is a String"),
                #"list.row.saved \(saved)"#: ValueTypes(["%@"], "RelativeDateTimeFormatter gives a String"),
                #"list.row.lookSaved \(design) \(saved)"#: ValueTypes(["%@", "%@"], "the design and the time: Strings"),
                #"list.action.duplicate.label \(row.label)"#: ValueTypes(["%@"], "CVRow's label is a String"),
                #"list.action.edit.label \(row.label)"#: ValueTypes(["%@"], "CVRow's label is a String"),
                #"list.action.export.label \(row.label)"#: ValueTypes(["%@"], "CVRow's label is a String"),
                #"editor.entry.since \(since)"#: ValueTypes(["%@"], "EntryYears' first year is a String"),
                #"list.delete.title \(row.label)"#: ValueTypes(["%@"], "CVRow's label is a String"),
                #"list.copy.title \(row.label)"#: ValueTypes(["%@"], "CVRow's label is a String"),
                #"list.copy.title \(title)"#: ValueTypes(["%@"], "makeShell's copyTitle takes a String"),
                #"list.rowFailure.hide \(failure.label)"#: ValueTypes(["%@"], "RowFailure's label is a String"),
                #"list.notice \(notice.count)"#: ValueTypes(["%lld"], "StoreNotice's count is an Int"),
                #"editor.section.count \(count)"#: ValueTypes(["%lld"], "EditorViewModel's count(of:) is an Int"),
                #"export.pages \(pages)"#: ValueTypes(["%lld"], "ExportedDocument's pages is an Int"),
                #"export.preview.open \(pages)"#: ValueTypes(["%lld"], "ExportedDocument's pages is an Int"),
                #"export.updated \(pages)"#: ValueTypes(["%lld"], "RemadePDF's pages is an Int"),
                #"export.headings \(name)"#: ValueTypes(["%@"], "LanguageName gives the language's name as a String"),
                #"export.error.too_many_pages \(required) \(pages)"#: ValueTypes(["%lld", "%lld"], "ExportStatus.truncated holds two Ints"),
                #"export.status.incomplete \(missing)"#: ValueTypes(["%lld"], "ExportStatus.incomplete holds an Int"),
                #"export.status.text_not_visible \(lines)"#: ValueTypes(["%lld"], "ExportStatus.textNotVisible holds an Int"),
                #"list.kept.open.label \(notice.label)"#: ValueTypes(["%@"], "KeptNotice's label is a String"),
                #"list.kept.retry.label \(notice.label)"#: ValueTypes(["%@"], "KeptNotice's label is a String"),
                #"editor.notice.textTooLong.named \(name)"#: ValueTypes(["%@"], "StatusNotice resolves the field's label to a String"),
                #"editor.row.delete.named \(name)"#: ValueTypes(["%@"], "EditorRowView's name is a String"),
                #"editor.row.delete.title \(name)"#: ValueTypes(["%@"], "EditorRowView's name is a String"),
                #"editor.row.delete.title \(removalName)"#: ValueTypes(["%@"], "EntryPage's removalName is a String"),
                #"editor.row.moveUp.named \(name)"#: ValueTypes(["%@"], "EditorRowView's name is a String"),
                #"editor.row.moveDown.named \(name)"#: ValueTypes(["%@"], "EditorRowView's name is a String"),
                #"settings.about.versionBuild \(settings.version) \(settings.build)"#:
                    ValueTypes(["%@", "%@"], "SettingsViewModel's version and build are Strings"),
                #"editor.level \(level) \(EditorChoices.skillLevels.count)"#: ValueTypes(
                    ["%lld", "%lld"], "a skill level and the number of levels are Ints"),
                #"editor.chip.level \(level.value) \(level.scale)"#: ValueTypes(
                    ["%lld", "%lld"], "ChipLevel's value and scale are Ints"),
                #"editor.chip.level.spoken \(level.value) \(level.scale)"#: ValueTypes(
                    ["%lld", "%lld"], "ChipLevel's value and scale are Ints"),
                #"import.review.field.experience \(entry)"#: ValueTypes(["%lld"], "ReviewedField's entry is an Int"),
                #"import.review.field.experiencePeriod \(entry)"#: ValueTypes(["%lld"], "ReviewedField's entry is an Int"),
                #"import.review.field.education \(entry)"#: ValueTypes(["%lld"], "ReviewedField's entry is an Int"),
                #"import.review.field.educationPeriod \(entry)"#: ValueTypes(["%lld"], "ReviewedField's entry is an Int"),
                #"import.review.field.educationLocation \(entry)"#: ValueTypes(["%lld"], "ReviewedField's entry is an Int"),
                #"import.review.field.language \(entry)"#: ValueTypes(["%lld"], "ReviewedField's entry is an Int"),
                #"import.review.field.languageNotKept \(entry)"#: ValueTypes(["%lld"], "ReviewedField's entry is an Int"),
                #"import.review.field.certificationYear \(entry)"#: ValueTypes(["%lld"], "ReviewedField's entry is an Int"),
                #"import.opened.message \(reason)"#: ValueTypes(["%@"], "OpenedFileDialog's reason is a String"),
                #"import.opened.archive.message \(reason)"#: ValueTypes(["%@"], "OpenedFileDialog's reason is a String"),
                #"import.review.field.certification \(entry)"#: ValueTypes(["%lld"], "ReviewedField's entry is an Int"),
                #"legacyImport.summary \(report.leftOut.count)"#: ValueTypes(["%lld"], "an array's count is an Int"),
                #"legacyImport.row.label \(name) \(details)"#: ValueTypes(
                    ["%@", "%@"], "a row's label and its details as a list are Strings"),
                #"legacyImport.row.toCheck \(name) \(details)"#: ValueTypes(
                    ["%@", "%@"], "a row's label and its details as a list are Strings"),
                #"legacyImport.result.kept \(count)"#: ValueTypes(["%lld"], "LegacyReportState.keptSome holds an Int"),
                #"legacyImport.failed.count \(report.notImportedTotal)"#: ValueTypes(["%lld"], "notImportedTotal is an Int"),
                #"legacyImport.failed.damaged \(line.count)"#: ValueTypes(["%lld"], "NotImportedCount's count is an Int"),
                #"corrections.card.title \(count)"#: ValueTypes(["%lld"], "a number of the page, an Int"),
                #"corrections.card.cutOff \(count)"#: ValueTypes(["%lld"], "a number of the page, an Int"),
                #"corrections.card.andCutOffs \(cutOffs)"#: ValueTypes(["%lld"], "a number of the page, an Int"),
                #"corrections.toDecide \(count)"#: ValueTypes(["%lld"], "a number of the page, an Int"),
                #"corrections.change.accent \(word)"#: ValueTypes(["%@"], "WordChange holds words"),
                #"corrections.change.capital \(word)"#: ValueTypes(["%@"], "WordChange holds words"),
                #"corrections.change.small \(word)"#: ValueTypes(["%@"], "WordChange holds words"),
                #"corrections.change.commaAdded \(word)"#: ValueTypes(["%@"], "WordChange holds words"),
                #"corrections.change.commaRemoved \(word)"#: ValueTypes(["%@"], "WordChange holds words"),
                #"corrections.change.fullStopAdded \(word)"#: ValueTypes(["%@"], "WordChange holds words"),
                #"corrections.change.punctuation \(word)"#: ValueTypes(["%@"], "WordChange holds words"),
                #"corrections.change.added \(words)"#: ValueTypes(["%@"], "WordChange holds words"),
                #"corrections.change.removed \(words)"#: ValueTypes(["%@"], "WordChange holds words"),
                #"corrections.change.becomes \(written) \(proposed)"#: ValueTypes(
                    ["%@", "%@"], "WordChange holds words"),
                #"corrections.action \(String(localized: title)) \(item.place.words)"#: ValueTypes(
                    ["%@", "%@"], "a button's words and the text's place, two Strings"),
                #"readyLines.answer.skillToCheck \(skill)"#: ValueTypes(["%@"], "ReadyLinesAnswer's skill is a String"),
                #"readyLines.answer.toCheck \(toCheck.count)"#: ValueTypes(["%lld"], "an array's count is an Int"),
                #"readyLines.answer.toCheck.phrase \(String(localized: words)) \(line)"#: ValueTypes(
                    ["%@", "%@"], "the words so far, looked up, and a line of the CV, a String"),
                #"readyLines.inTheCV \(count)"#: ValueTypes(["%lld"], "ReadyLinesProgress holds an Int"),
                #"readyLines.waiting \(count)"#: ValueTypes(["%lld"], "ReadyLinesProgress holds an Int"),
                #"readyLines.both \(taken) \(waiting)"#: ValueTypes(["%@", "%@"], "two texts already looked up"),
                #"readyLines.source.translated \(name)"#: ValueTypes(["%@"], "the database's name, looked up"),
                #"readyLines.credits.next \($0) \($1)"#: ValueTypes(["%@", "%@"], "two credits, looked up"),
                #"readyLines.credits \(all)"#: ValueTypes(["%@"], "the credits as one String"),
                #"readyLines.closeTrade \(heading.trade)"#: ValueTypes(["%@"], "ReadyLinesHeading's trade is a String"),
                #"readyLines.section.taken \(taken) \(total)"#:
                    ValueTypes(["%lld", "%lld"], "ReadyLinesSection's counts are Ints"),
                #"readyLines.section.taken.spoken \(taken) \(total)"#:
                    ValueTypes(["%lld", "%lld"], "ReadyLinesSection's counts are Ints"),
                #"readyLines.more \(skills.more)"#: ValueTypes(["%lld"], "ReadyLinesSection's more is an Int"),
                #"readyLines.more \(list.more)"#: ValueTypes(["%lld"], "ExampleList's more is an Int"),
                #"readyLines.export.waiting \(waiting)"#: ValueTypes(["%lld"], "how many lines wait, an Int"),
                #"legacyImport.failed.notSaved \(line.count)"#: ValueTypes(["%lld"], "NotImportedCount's count is an Int"),
            ],
            // The design system's views take a key; the screens hand one to ErrorStateView as title:, message:,
            // code: and retryTitle:.
            extraViews: ["ActionButton", "ScreenTitle", "LoadingView", "WholeWordsText", "BottomButton"],
            extraArguments: ["title", "message", "code", "retryTitle"],
            symbolNameFiles: [
                "PrestoCVNext/DesignSystem/Symbols.swift":
                    "the names of system symbols, one per role; SymbolNamesTests holds the file to them",
            ],
            // Deny by default: English written anywhere in a view (a ternary, a local, a multiline literal) is not translated.
            everyLiteralInViews: true,
            // French typography: the texts of the new app write a space that cannot break before : ; ? ! and inside « ».
            frenchNoBreakSpaces: true))

    static let all = [next]

    func findings() throws -> StringFindings {
        try StringChecks.run(
            catalog: Repository.root.appendingPathComponent(catalog),
            sources: SwiftSource.trackedFiles(in: folders), rules: rules)
    }
}

@Suite("String catalogs - the checks every catalog passes")
struct StringCatalogTests {
    @Test("Every key that the code looks up is in the catalog", arguments: CatalogUnderCheck.all)
    func everyLookedUpKeyIsInTheCatalog(_ pair: CatalogUnderCheck) throws {
        let missing = try pair.findings().lookedUpButMissing

        #expect(missing.isEmpty, "Keys that are looked up but missing from the catalog: \(missing)")
    }

    @Test("Every key has a text in each language, marked as translated", arguments: CatalogUnderCheck.all)
    func everyKeyHasATextInEveryLanguage(_ pair: CatalogUnderCheck) throws {
        let findings = try pair.findings()

        #expect(findings.missingLanguage.isEmpty, "Keys without a text in a language: \(findings.missingLanguage)")
        #expect(findings.notTranslated.isEmpty, "Texts empty or not marked translated: \(findings.notTranslated)")
    }

    @Test("No text is copied from English, except those that read the same", arguments: CatalogUnderCheck.all)
    func noTextIsCopiedFromEnglish(_ pair: CatalogUnderCheck) throws {
        let copied = try pair.findings().copiedFromEnglish

        #expect(copied.isEmpty, "Keys with a text copied from English: \(copied)")
    }

    @Test("Each text keeps the placeholders of the English text", arguments: CatalogUnderCheck.all)
    func textsKeepThePlaceholders(_ pair: CatalogUnderCheck) throws {
        let mismatched = try pair.findings().otherPlaceholders

        #expect(mismatched.isEmpty, "Keys whose placeholders differ from English: \(mismatched)")
    }

    @Test("Spanish, French, Italian and Portuguese texts are written in sentence case, not in English title case", arguments: CatalogUnderCheck.all)
    func noEnglishTitleCase(_ pair: CatalogUnderCheck) throws {
        let titleCase = try pair.findings().titleCase

        #expect(titleCase.isEmpty, "Texts with capitals of an English title: \(titleCase)")
    }

    @Test("French texts have a space that cannot break before : ; ? ! » and after «, where the catalog asks for it", arguments: CatalogUnderCheck.all)
    func frenchSpacesCannotBreak(_ pair: CatalogUnderCheck) throws {
        let breaking = try pair.findings().breakingSpacesInFrench

        #expect(breaking.isEmpty, "French texts with a space that can break before a mark (write U+00A0): \(breaking)")
    }

    @Test("The texts promise no future availability or readiness, in any language", arguments: CatalogUnderCheck.all)
    func textsPromiseNoAvailability(_ pair: CatalogUnderCheck) throws {
        let promises = try pair.findings().availabilityPromises

        #expect(promises.isEmpty, "Texts that promise future availability or readiness: \(promises)")
    }

    @Test("Every key of the catalog is used by the code", arguments: CatalogUnderCheck.all)
    func noKeyIsUnused(_ pair: CatalogUnderCheck) throws {
        let unused = try pair.findings().unused

        #expect(unused.isEmpty, "Keys that no code uses: \(unused)")
    }

    @Test("No exemption outlives its defect", arguments: CatalogUnderCheck.all)
    func exemptionsAreStillNeeded(_ pair: CatalogUnderCheck) throws {
        let stale = try StringChecks.staleExemptions(
            catalog: Repository.root.appendingPathComponent(pair.catalog),
            sources: SwiftSource.trackedFiles(in: pair.folders), rules: pair.rules)

        #expect(stale.isEmpty, "Exemptions to remove: \(stale)")
    }

    @Test("Each catalog has keys, and each folder of sources has files, so that no check passes by reading nothing", arguments: CatalogUnderCheck.all)
    func theChecksReadSomething(_ pair: CatalogUnderCheck) throws {
        let catalog = try LocalizationCatalog(contentsOf: Repository.root.appendingPathComponent(pair.catalog))
        let files = try SwiftSource.trackedFiles(in: pair.folders)

        #expect(!catalog.keys.isEmpty)
        for folder in pair.folders {
            #expect(files.contains { $0.path.contains("/\(folder)/") }, "No Swift file under \(folder)")
        }
    }
}
