#if os(iOS)
import PrestoCVPresentation
import Testing
import UIKit

/// The rows of the form: each section adds one, names it, moves it and deletes it after asking. On a phone a job, a
/// study, a language, a certification and a profile open on a page of their own; on a wide screen they stay in the
/// form.
@MainActor
@Suite("Editor rows: added, named, moved, and deleted only after asking", .keyboardToItself)
struct EditorRowsTests {
    private static let everySection = [
        "experiences": #"[{"role":"Foreman","company":"Venn Build","location":"Leipzig","description":"","#
            + #""start":{"year":2015},"end":{"year":2019},"current":false},"#
            + #"{"role":"Mason","company":"Oak Yard","location":"","description":"","start":{"year":2020},"#
            + #""current":true}]"#,
        "education": #"[{"degree":"Surveying","school":"North College","description":"","start":{"year":2010},"#
            + #""end":{"year":2012},"current":false}]"#,
        "skills": #"[{"name":"Welding","level":4},{"name":"Rigging"}]"#,
        "languages": #"[{"language":"German","proficiency":"b2"}]"#,
        "certifications": #"[{"name":"Crane licence","issuer":"Crane Board","description":"","issued":{"year":2018}}]"#,
        "profiles": #"[{"platform":"Mastodon","link":"https://example.com/portfolio/dario-venn"}]"#,
        "interests": #"["Cycling"]"#,
    ]
    private let ask = String(localized: "editor.row.delete.title \("Rigging")")
    private let delete = String(localized: "editor.row.delete")

    @Test("On a phone each entry reads its texts, its years and its level in one row")
    func rowsReadTheirEntry() async throws {
        try await open { screen, _ in
            let rows = [
                ["Foreman", "Venn Build", "2015 – 2019", "Leipzig"],
                ["Mason", "Oak Yard", String(localized: "editor.entry.since \("2020")")],
                ["Surveying", "North College", "2010 – 2012"],
                ["German", String(localized: "editor.proficiency.b2")],
                ["Crane licence", "Crane Board", "2018"], ["Mastodon"],
            ]
            for row in rows {
                let isRead = screen.names.contains { name in row.allSatisfy { name.contains($0) } }
                #expect(isRead, "\(row) is read in one row among \(screen.names)")
            }
            // A menu reads what is chosen in it after its name
            let level = String(localized: "editor.field.level") + ", " + String(localized: "editor.level \(4) \(5)")
            try await screen.wait("\(level) is read") { screen.names.contains(level) }
        }
    }

    @Test("The skill deleted is asked about by name, and Cancel keeps it")
    func deletionAsksFirst() async throws {
        try await open { screen, editor in
            let remove = String(localized: "editor.row.delete.named \("Rigging")")
            try screen.perform(remove)
            try await screen.waitToBeAsked(ask)
            #expect(screen.question?.message == String(localized: "editor.row.delete.message"))
            #expect(editor.content.skills.map(\.name) == ["Welding", "Rigging"])
            try await screen.answer(String(localized: "editor.cancel"))
            #expect(editor.content.skills.map(\.name) == ["Welding", "Rigging"])
        }
    }

    @Test("Delete at the question takes only the skill asked about")
    func deletionTakesOnlyTheRow() async throws {
        try await open { screen, editor in
            let remove = String(localized: "editor.row.delete.named \("Rigging")")
            try screen.perform(remove)
            try await screen.waitToBeAsked(ask)
            try await screen.answer(delete)
            try await screen.wait("The skill goes") { !screen.actions.contains(remove) }
            #expect(editor.content.skills.map(\.name) == ["Welding"])
        }
    }

    @Test("A row moves up and down by name, and the ends of the section offer no way out of it")
    func rowsMove() async throws {
        try await open { screen, editor in
            let up = String(localized: "editor.row.moveUp.named \("Rigging")")
            let down = String(localized: "editor.row.moveDown.named \("Rigging")")
            #expect(!screen.actions.contains(down))
            try screen.perform(up)
            #expect(editor.content.skills.map(\.name) == ["Rigging", "Welding"])
            try await screen.wait("Rigging can go down again") { screen.actions.contains(down) }
            #expect(!screen.actions.contains(up))
            try screen.perform(down)
            #expect(editor.content.skills.map(\.name) == ["Welding", "Rigging"])
        }
    }

    @Test("Each section adds an entry with the cursor in its first field, on its own page where it has one",
          arguments: Added.all)
    func sectionsAdd(_ added: Added) async throws {
        try await ShellInProcess.show([.foreman], in: .longForm) { app in
            let editor = try await app.openFirst()
            let unnamed = Self.words("editor.unnamed." + added.name)
            let field = Self.words("editor.field." + added.field)
            try app.screen.tap(Self.words("editor.add." + added.name))
            try await app.screen.wait("The first field of the row shows") { app.screen.text(in: field) == "" }
            try await app.screen.wait("The cursor is in that field") { app.screen.hasTheCursor(field) }
            #expect((editor.openedEntry != nil) == added.hasPage)
            if added.section == .education {
                #expect(app.screen.text(in: Self.words("editor.field.description")) == "",
                        "A new study shows its empty description")
            }
            if added.section == .certifications {
                #expect(app.screen.text(in: Self.words("editor.field.year")) == "",
                        "A new certification has no year yet")
                #expect(app.screen.prompt(in: Self.words("editor.field.year")) == Self.words("editor.field.year"),
                        "The empty year shows its prompt")
            }
            try app.screen.type("Northwind", into: field)
            if added.hasPage {
                editor.closeEntry()
                try await app.screen.wait(for: "Northwind")
            }
            let remove = String(localized: "editor.row.delete.named \("Northwind")")
            try await app.screen.wait("The row is known by its text") { app.screen.actions.contains(remove) }

            try app.screen.perform(remove)
            try await app.screen.waitToBeAsked(String(localized: "editor.row.delete.title \("Northwind")"))
            try await app.screen.answer(delete)
            try await app.screen.wait("The row goes") { !app.screen.actions.contains(remove) }

            // A row with no text is known by its section, and goes without a question
            editor.addRow(to: added.section)
            editor.closeEntry()
            let removeUnnamed = String(localized: "editor.row.delete.named \(unnamed)")
            try await app.screen.wait("The unnamed row shows") { app.screen.actions.contains(removeUnnamed) }
            try app.screen.perform(removeUnnamed)
            try await app.screen.wait("The unnamed row goes") { !app.screen.actions.contains(removeUnnamed) }
            #expect(app.screen.question == nil)
        }
    }

    @Test("The page of a job shows its texts, stores what is typed, and its delete asks before it closes")
    func jobPage() async throws {
        try await open { screen, editor in
            try screen.tap("Foreman")
            let company = String(localized: "editor.field.company")
            try await screen.wait("The page opens") { screen.text(in: company) == "Venn Build" }
            #expect(screen.text(in: String(localized: "editor.field.role")) == "Foreman")
            #expect(screen.text(in: String(localized: "editor.period.startYear")) == "2015")
            #expect(screen.text(in: String(localized: "editor.period.endYear")) == "2019")
            let page = try #require(Self.pageInFront(of: screen))
            let pageTitle = try #require(page.navigationItem.title)
            #expect(pageTitle == String(localized: "editor.entry.title.experience"))
            // The status is in the page's bar, under its title, and not in its form too
            let saved = String(localized: "editor.status.saved")
            let bar = try #require(page.navigationController?.navigationBar)
            let status = try #require(VoiceOverTree.element(named: saved, under: bar), "The bar has a status")
            #expect(VoiceOverTree.element(named: saved, under: page.view) == nil, "The form does not repeat it")
            let roleField = String(localized: "editor.field.role")
            let role = try #require(VoiceOverTree.element(named: roleField, under: page.view))
            #expect(status.accessibilityFrame.maxY <= role.accessibilityFrame.minY, "The status comes first")
            try screen.type("Venn & Sons", into: company)
            #expect(editor.content.experiences.first?.company == "Venn & Sons")

            try await screen.leaveTheField()
            try screen.tap(String(localized: "editor.entry.delete.experience"))
            try await screen.waitToBeAsked(String(localized: "editor.row.delete.title \("Foreman")"))
            let message = try #require(screen.question?.message)
            #expect(message == String(localized: "editor.row.delete.message"))
            try await screen.answer(String(localized: "editor.cancel"))
            #expect(editor.content.experiences.count == 2)
            #expect(editor.openedEntry != nil && screen.text(in: company) != nil, "Cancel keeps the page")
            try screen.tap(String(localized: "editor.entry.delete.experience"))
            try await screen.waitToBeAsked(String(localized: "editor.row.delete.title \("Foreman")"))
            try await screen.answer(delete)
            try await screen.wait("The page closes") { screen.text(in: company) == nil }
            #expect(editor.content.experiences.map(\.role) == ["Mason"])
        }
    }

    @Test("A period that ends before it starts is noted once it is left; “I work here now” takes the end away")
    func periodOfAJob() async throws {
        let endYear = String(localized: "editor.period.endYear")
        let note = String(localized: "editor.note.endBeforeStart")
        try await open { screen, editor in
            try screen.tap("Foreman")
            try await screen.wait("The page opens") { screen.text(in: endYear) == "2019" }
            let month = String(localized: "editor.period.startMonth") + ", " + String(localized: "editor.date.noMonth")
            try await screen.wait("\(month) is read") { screen.names.contains(month) }
            try screen.type("2012", into: endYear)
            try await screen.leaveTheField()
            try await screen.waitForNote(note)

            try screen.tap(String(localized: "editor.period.current.job"))
            try await screen.wait("The end goes") { screen.text(in: endYear) == nil }
            #expect(!screen.notes.contains(note))
            #expect(editor.content.experiences.first?.period.isCurrent == true)
        }
    }

    @Test("A link that cannot be read is noted on the page of its certification, and so is a year")
    func certificationNotes() async throws {
        let link = String(localized: "editor.field.link")
        try await open { screen, _ in
            try screen.tap("Crane licence")
            try await screen.wait("The page opens") { screen.text(in: link) != nil }
            try screen.type("crane board", into: link)
            try await screen.leaveTheField()
            try await screen.waitForNote(String(localized: "editor.note.link"))
            try screen.type("19", into: String(localized: "editor.field.year"))
            try await screen.leaveTheField()
            try await screen.waitForNote(String(localized: "editor.note.issued"))
        }
    }

    @Test("While the rows are reordered every section offers its minus; Done puts them away")
    func reorderingShowsTheControls() async throws {
        try await open { screen, editor in
            #expect(screen.reads(String(localized: "editor.rows.hint")))
            let edited = { Self.cells(under: screen.window).filter(Self.showsItsMinus).count }
            #expect(edited() == 0)
            editor.perform(.reorder)
            // Two jobs, two skills and one row of each of the other five sections
            try await screen.wait("Every row is edited") { edited() >= 9 }
            #expect(edited() == 9)
            editor.stopReordering()
            try await screen.wait("No row is edited") { edited() == 0 }
        }
    }

    @Test("The bar's Done ends the reordering")
    func doneEndsTheReordering() async throws {
        try await open { screen, editor in
            let edited = { Self.cells(under: screen.window).filter(Self.showsItsMinus).count }
            editor.perform(.reorder)
            try await screen.wait("Every row is edited") { edited() >= 9 }
            // The system's own word, in the language of the simulator
            try await screen.wait(for: "Done")
            try screen.tap("Done")
            try await screen.wait("No row is edited") { edited() == 0 }
        }
    }

    @Test("At the largest text every field, menu and button of the editor is tall enough to tap and fits the screen")
    func largestText() async throws {
        let labels = [
            "editor.field.summary", "editor.field.skill", "editor.field.level", "editor.field.interest",
            "editor.add.experience", "editor.add.education", "editor.add.skill", "editor.add.language",
            "editor.add.certification", "editor.add.profile", "editor.add.interest",
        ].map(Self.words)
        let details = [
            "editor.field.title", "editor.field.fullName", "editor.field.professionalTitle", "editor.field.email",
            "editor.field.phone", "editor.field.location", "editor.field.website",
        ].map(Self.words)
        let dates = [
            "editor.period.startMonth", "editor.period.startYear", "editor.period.current.job",
            "editor.period.endMonth", "editor.period.endYear",
        ].map(Self.words)
        try await open(in: .longFormAtTheLargestText) { screen, editor in
            // The status stands in the form, where a bar has no room for it
            #expect(screen.reads(String(localized: "editor.status.saved")))
            let rows = ["Foreman", "Surveying", "German", "Crane licence", "Mastodon"]
            for name in [ScreenInProcess.card(of: editor)] + labels + rows {
                try await Self.canBeTapped(name, on: screen)
            }
            try await screen.openDetails(of: editor)
            for name in details { try await Self.canBeTapped(name, on: screen) }
            try await screen.leaveDetails(of: editor)
            let job = try #require(editor.content.experiences.first)
            editor.openEntry(in: .experiences, id: job.id)
            try await screen.wait(for: dates[0])
            for name in dates { try await Self.canBeTapped(name, on: screen) }
        }
    }

    // MARK: Helpers

    /// A section, its first field and whether its entries have a page on a phone; `name` is how the words' keys call
    /// it.
    struct Added: Sendable, CustomTestStringConvertible {
        let section: EditorSection
        let name: String
        let field: String
        let hasPage: Bool
        var testDescription: String { name }

        static let all = [
            Added(section: .experiences, name: "experience", field: "role", hasPage: true),
            Added(section: .education, name: "education", field: "degree", hasPage: true),
            Added(section: .skills, name: "skill", field: "skill", hasPage: false),
            Added(section: .languages, name: "language", field: "language", hasPage: true),
            Added(section: .certifications, name: "certification", field: "certification", hasPage: true),
            Added(section: .profiles, name: "profile", field: "platform", hasPage: true),
            Added(section: .interests, name: "interest", field: "interest", hasPage: false),
        ]
    }

    /// Only at the accessibility sizes does the field wrap, and only there does Return arrive as a line break.
    @Test("At the largest text, Return in a row's field ends the typing and leaves the text as it was")
    func returnInARow() async throws {
        try await open(in: .longFormAtTheLargestText) { screen, editor in
            try screen.tap("Foreman")
            let company = String(localized: "editor.field.company")
            try await screen.wait("The page opens") { screen.text(in: company) == "Venn Build" }
            try screen.type("Venn & Sons", into: company)
            let done = String(localized: "editor.done")
            try await screen.wait(for: done)
            try screen.typeReturn(into: company)
            try await screen.wait("The keyboard goes") { !screen.shows(done) }
            #expect(screen.text(in: company) == "Venn & Sons")
            #expect(editor.content.experiences.first?.company == "Venn & Sons")
        }
    }

    @Test("Going back from a job's page returns to the form with the job still there")
    func backFromAPage() async throws {
        try await open { screen, editor in
            try screen.tap("Foreman")
            let company = String(localized: "editor.field.company")
            try await screen.wait("The page opens") { screen.text(in: company) == "Venn Build" }
            #expect(editor.openedEntry != nil)
            let root = try #require(screen.window.rootViewController)
            let bars = Self.navigation(under: root).filter { $0.viewControllers.count > 1 }
            try #require(bars.last).popViewController(animated: false)
            try await screen.wait("The page is closed") { editor.openedEntry == nil }
            #expect(editor.content.experiences.map(\.role) == ["Foreman", "Mason"])
        }
    }

    @Test("A period puts the year before the month where the language writes it so", arguments: [
        ("en_US", false), ("ja_JP", true),
    ])
    func orderOfAPeriod(locale: String, yearFirst: Bool) async throws {
        let cv = SeededCV.foreman(holding: Self.everySection)
        try await ShellInProcess.show([cv], in: .longForm, locale: Locale(identifier: locale)) { app in
            let editor = try await app.openFirst()
            let job = try #require(editor.content.experiences.first)
            editor.openEntry(in: .experiences, id: job.id)
            let year = String(localized: "editor.period.startYear")
            let month = String(localized: "editor.period.startMonth")
            try await app.screen.wait("The page opens") { app.screen.text(in: year) == "2015" }
            let yearFrame = app.screen.frame(of: year)
            let monthFrame = app.screen.frame(of: month)
            #expect(!yearFrame.isEmpty && !monthFrame.isEmpty)
            #expect((yearFrame.minX < monthFrame.minX) == yearFirst, "Year \(yearFrame), month \(monthFrame)")
        }
    }

    /// The page pushed over the form of the CV; nil while the form is in front.
    private static func pageInFront(of screen: ScreenInProcess) -> UIViewController? {
        screen.window.rootViewController.map(navigation(under:))?.last { $0.viewControllers.count > 1 }?
            .topViewController
    }

    private static func navigation(under controller: UIViewController) -> [UINavigationController] {
        let own = (controller as? UINavigationController).map { [$0] } ?? []
        return own + controller.children.flatMap(navigation(under:))
    }

    private func open(
        in shape: ScreenShape = .longForm, _ body: (ScreenInProcess, EditorViewModel) async throws -> Void
    ) async throws {
        try await ShellInProcess.show([.foreman(holding: Self.everySection)], in: shape) { app in
            let editor = try await app.openFirst()
            try await body(app.screen, editor)
        }
    }

    /// The words of a key put together from its parts: a literal with a value in it would be a key of its own.
    private static func words(_ key: String) -> String {
        String(localized: String.LocalizationValue(key))
    }

    private static func cells(under view: UIView) -> [UICollectionViewCell] {
        if let cell = view as? UICollectionViewCell { return [cell] }
        return view.subviews.flatMap(cells(under:))
    }

    /// Whether the row is edited and its content has moved aside, as the system's minus at its leading edge makes it.
    private static func showsItsMinus(_ cell: UICollectionViewCell) -> Bool {
        cell.configurationState.isEditing && cell.contentView.frame.minX > 20
    }

    private static func canBeTapped(
        _ name: String, on screen: ScreenInProcess, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        try await screen.wait(for: name, sourceLocation: sourceLocation)
        // The header of the summary has the name of its field, and is not what a person taps
        let named = VoiceOverTree.elements(under: screen.front).filter { !$0.accessibilityTraits.contains(.header) }
        let element = named.first { $0.accessibilityLabel == name }
            ?? named.first { $0.accessibilityLabel?.hasPrefix(name) == true }
        let frame = try #require(element, "\(name) can be tapped", sourceLocation: sourceLocation).accessibilityFrame
        // A frame comes as a float: 44 points read 43.99…
        #expect(frame.height > 43.99, "\(name) is tall enough to tap: \(frame)", sourceLocation: sourceLocation)
        #expect(
            frame.minX >= -0.5 && frame.maxX <= screen.window.bounds.maxX + 0.5, "\(name) fits the screen: \(frame)",
            sourceLocation: sourceLocation)
    }
}
#endif
