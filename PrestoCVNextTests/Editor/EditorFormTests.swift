#if os(iOS)
import PrestoCVPresentation
import SwiftUI
import Testing
import UIKit
@testable import PrestoCV

/// What the editor's form shows of a CV and how its rows fit the screen: long texts whole, a date in one row, the hint
/// and the handles only where they help, and the pages of the entries at the largest text size.
@MainActor
@Suite("Editor form: texts whole, dates in one row, hints and handles where they help", .keyboardToItself)
struct EditorFormTests {
    private static let two = [
        "experiences": #"[{"role":"Foreman","company":"Venn Build","location":"","description":"","#
            + #""start":{"year":2015,"month":3},"end":{"year":2019,"month":6},"current":false}]"#,
        "education": #"[{"degree":"Surveying","school":"North College","description":"","current":false}]"#,
        "skills": #"[{"name":"Welding"},{"name":"Rigging"}]"#,
        "languages": #"[{"language":"German","proficiency":"b2"}]"#,
        "certifications": #"[{"name":"Crane licence","issuer":"","description":"","issued":{"year":2018}}]"#,
        "profiles": #"[{"platform":"Mastodon","link":"https://example.com/portfolio/dario-venn"}]"#,
        "interests": #"["Cycling"]"#,
    ]

    // MARK: Texts

    @Test("A summary of many lines shows whole")
    func longSummaryShowsWhole() async throws {
        let summary = Array(repeating: "Runs crews of twelve on sites of every size.", count: 12).joined(separator: " ")
        try await open(.foreman) { screen, editor in
            editor.content.summary = summary
            try await Self.showsWhole(summary, over: 5, on: screen)
        }
    }

    @Test("At the largest text a long name, job title and e-mail address wrap and stay whole in their fields")
    func longDetailsWrap() async throws {
        var cv = SeededCV.foreman
        cv.title = "Senior Warehouse Logistics Coordinator for the Northern Distribution Hub"
        cv.email = "mara.ellison@example.com"
        let role = "Senior Backend Engineer, Payments Platform"
        try await open(cv, in: .longFormAtTheLargestText) { screen, editor in
            editor.content.professionalTitle = role
            try await screen.openDetails(of: editor)
            for text in [cv.title, cv.email, role] { try await Self.showsWhole(text, over: 1, on: screen) }
        }
    }

    /// Without a title a CV takes the name of its person: this one has neither.
    @Test("A CV without a title is called Untitled CV in the bar")
    func untitledInTheBar() async throws {
        var cv = SeededCV.foreman
        cv.title = ""
        cv.name = ""
        try await open(cv) { screen, _ in
            let untitled = String(localized: "shell.bar.untitled")
            // The list calls the CV the same, in a name that goes on with the rest of its row
            try await screen.wait("The bar says \(untitled)") { screen.names.contains(untitled) }
        }
    }

    @Test("A phone without digits is noted once it is left, not while it is typed; one with digits is stored")
    func phoneWithoutDigits() async throws {
        let phone = String(localized: "editor.field.phone")
        let note = String(localized: "editor.note.phone")
        let unreadable = String(localized: "editor.status.unreadable")
        try await open(.foreman) { screen, editor in
            try await screen.openDetails(of: editor)
            try screen.type("abc", into: phone)
            // Not `saveNow()`, the person's own attempt to store, which names every problem at once
            await editor.saveWhatItShows()
            try await screen.waitToRead(String(localized: "editor.status.pending"))
            try await screen.stays("A phone being typed gets no note") {
                !screen.notes.contains(note) && !screen.reads(unreadable)
            }
            try await screen.leaveTheField()
            try await screen.waitForNote(note)
            try await screen.waitToRead(unreadable)

            try screen.type("+49 30 1234", into: phone)
            try await screen.leaveTheField()
            try await screen.waitToRead(String(localized: "editor.status.saved"))
            #expect(!screen.notes.contains(note))
            #expect(screen.text(in: phone) == "+49 30 1234")
        }
    }

    /// The status tells the person to look for a note, which stands under the link and not in sight of the bar.
    @Test("A link that is no address is noted once it is left, not while it is typed; a right one is stored",
          arguments: [EditorSection.certifications, .profiles])
    func linkThatIsNoAddress(in section: EditorSection) async throws {
        let link = String(localized: "editor.field.link")
        let note = String(localized: "editor.note.link")
        let unreadable = String(localized: "editor.status.unreadable")
        try await open(.foreman(holding: Self.two)) { screen, editor in
            let profile = try #require(editor.content.profiles.first)
            let certification = try #require(editor.content.certifications.first)
            editor.openEntry(in: section, id: section == .profiles ? profile.id : certification.id)
            let stored = section == .profiles ? profile.link : ""
            try await screen.wait("The page of \(section) opens") { screen.text(in: link) == stored }
            try screen.type("not an address", into: link)
            await editor.saveWhatItShows()
            try await screen.stays("A link being typed gets no note") {
                !screen.notes.contains(note) && !screen.reads(unreadable)
            }
            try await screen.leaveTheField()
            try await screen.waitForNote(note)
            try await screen.waitToRead(unreadable)

            try screen.type("https://example.com", into: link)
            try await screen.leaveTheField()
            try await screen.waitToRead(String(localized: "editor.status.saved"))
            #expect(!screen.notes.contains(note))
            #expect(screen.text(in: link) == "https://example.com")
        }
    }

    /// At the largest text the field wraps, and would keep a break. The field is given the action the menu's Paste
    /// sends it.
    @Test("A text of two lines pasted into a field of one line keeps its words, with a space for the break",
          .pasteboardToItself)
    func pastedBreakBecomesASpace() async throws {
        let oneLine = "Payments platform. Team of six."
        try await open(.foreman, in: .longFormAtTheLargestText) { screen, editor in
            try await screen.openDetails(of: editor)
            let name = String(localized: "editor.field.fullName")
            try screen.type("", into: name)
            try await screen.wait("The name is empty") { editor.content.fullName.isEmpty }
            let field = try #require(Self.textViews(under: screen.window).first { $0.isFirstResponder })
            UIPasteboard.general.string = "Payments platform.\nTeam of six."
            field.paste(nil)
            try await screen.wait("The text arrives") { editor.content.fullName.hasSuffix("Team of six.") }
            #expect(editor.content.fullName == oneLine)
            // Read from the screen: the form can make the field anew, and the one pasted into is then gone with its break
            try await screen.wait("The field on the screen shows \(oneLine)") { screen.text(in: name) == oneLine }
            try await screen.leaveTheField()
            try await screen.waitToRead(String(localized: "editor.status.saved"))
        }
    }

    // MARK: Dates

    @Test("A date is one row: its month and then its year, on one line at the trailing side")
    func dateIsOneRow() async throws {
        try await open(.foreman(holding: Self.two)) { screen, editor in
            editor.openEntry(in: .experiences, id: try #require(editor.content.experiences.first).id)
            let role = String(localized: "editor.field.role")
            try await screen.wait("The job's page opens") { screen.text(in: role) == "Foreman" }
            Self.isOneRow(
                month: String(localized: "editor.period.startMonth"),
                year: String(localized: "editor.period.startYear"), beside: role, on: screen)
            Self.isOneRow(
                month: String(localized: "editor.period.endMonth"),
                year: String(localized: "editor.period.endYear"), beside: role, on: screen)
        }
        try await open(.foreman(holding: Self.two)) { screen, editor in
            editor.openEntry(in: .certifications, id: try #require(editor.content.certifications.first).id)
            let name = String(localized: "editor.field.certification")
            try await screen.wait("The certification's page opens") { screen.text(in: name) == "Crane licence" }
            Self.isOneRow(
                month: String(localized: "editor.field.month"), year: String(localized: "editor.field.year"),
                beside: name, on: screen)
        }
    }

    @Test("“I work here now” takes the end's month and year away, and off again it brings them back empty")
    func currentJobClearsTheEnd() async throws {
        let year = String(localized: "editor.period.endYear")
        let month = String(localized: "editor.period.endMonth")
        let current = String(localized: "editor.period.current.job")
        try await open(.foreman(holding: Self.two)) { screen, editor in
            editor.openEntry(in: .experiences, id: try #require(editor.content.experiences.first).id)
            try await screen.wait("The page opens") { screen.text(in: year) == "2019" }
            #expect(screen.shows(month))

            try screen.tap(current)
            try await screen.wait("The end's year goes") { screen.text(in: year) == nil }
            #expect(!screen.shows(month), "The end's month goes with it")

            try screen.tap(current)
            try await screen.wait("The end comes back empty") { screen.text(in: year) == "" }
            let none = month + ", " + String(localized: "editor.date.noMonth")
            try await screen.wait("\(none) is read") { screen.names.contains(none) }
        }
    }

    // MARK: Rows

    @Test("The hint about moving and deleting comes with the first row")
    func hintComesWithARow() async throws {
        let hint = String(localized: "editor.rows.hint")
        try await open(.foreman) { screen, editor in
            #expect(screen.shows(String(localized: "editor.add.interest")), "The form reaches its last section")
            #expect(!screen.reads(hint), "No row needs no hint")
            editor.addRow(to: .profiles)
            editor.closeEntry()
            try await screen.waitToRead(hint)
        }
    }

    @Test("In edit mode every row has its minus, and only the rows of a section with two have a handle to move")
    func onlyRowsWithCompanyHaveAHandle() async throws {
        try await open(.foreman(holding: Self.two)) { screen, editor in
            let rows = { Self.cells(under: screen.window).filter { $0.configurationState.isEditing } }
            let edited = { rows().filter { $0.contentView.frame.minX > 20 }.count }
            // The handle takes the trailing end of its row
            let movable = { rows().filter { $0.bounds.width - $0.contentView.frame.maxX > 20 }.count }
            editor.perform(.reorder)
            try await screen.wait("Every row has its minus") { edited() == 8 }
            try await screen.wait("The two skills have a handle") { movable() == 2 }
            try await screen.stays("Only they have one") { movable() == 2 }
        }
    }

    // MARK: Largest text

    /// An entry whose page opens, and the names of the controls checked on it.
    struct Page: Sendable, CustomTestStringConvertible {
        let section: EditorSection
        let fields: [String]
        var dates: [String] = []
        var names: [String] {
            fields.map { String(localized: String.LocalizationValue("editor.field." + $0)) }
                + dates.map { String(localized: String.LocalizationValue("editor.period." + $0)) }
        }
        var testDescription: String { "\(section)" }

        static let all = [
            Page(section: .experiences, fields: ["role", "company", "location"],
                 dates: ["startMonth", "startYear", "endMonth", "endYear"]),
            Page(section: .education, fields: ["degree", "school"]),
            Page(section: .languages, fields: ["language", "proficiency"]),
            Page(section: .certifications, fields: ["certification", "month", "year"]),
            Page(section: .profiles, fields: ["platform", "link"]),
        ]
    }

    @Test("At the largest text the controls of an entry's page are tall enough to tap and fit the screen",
          arguments: Page.all, [ScreenShape.longFormAtTheLargestText.width, 844])
    func pagesAtTheLargestText(_ page: Page, width: CGFloat) async throws {
        var shape = ScreenShape.longFormAtTheLargestText
        shape.width = width
        try await open(.foreman(holding: Self.two), in: shape) { screen, editor in
            let ids = [
                EditorSection.experiences: editor.content.experiences.first?.id,
                .education: editor.content.education.first?.id,
                .languages: editor.content.languages.first?.id,
                .certifications: editor.content.certifications.first?.id,
                .profiles: editor.content.profiles.first?.id,
            ]
            // The form is in front until the page is pushed on it, and "Languages", its heading, starts like a field
            let form = try #require(Self.pageInFront(on: screen))
            editor.openEntry(in: page.section, id: try #require(ids[page.section] ?? nil))
            try await screen.wait("The page is pushed") { Self.pageInFront(on: screen).map { $0 !== form } ?? false }
            let front = try #require(Self.pageInFront(on: screen))
            for name in page.names {
                try await screen.wait("The page shows \(name)") { !Self.place(of: name, under: front).isEmpty }
                let frame = Self.place(of: name, under: front)
                // A frame comes as a float: 44 points read 43.99…
                #expect(frame.height > 43.99, "\(name) is tall enough to tap: \(frame)")
            }
            if let link = editor.content.profiles.first?.link, page.section == .profiles {
                try await Self.showsWhole(link, over: 1, on: screen)
            }
            // The views themselves: a row cuts the frames VoiceOver gets at its own edge
            let controls = Self.cells(under: front).flatMap(Self.controls(under:))
            #expect(controls.count >= page.names.count, "The controls of the page: \(controls)")
            for control in controls {
                let frame = control.convert(control.bounds, to: nil)
                #expect(frame.minX >= -0.5 && frame.maxX <= width + 0.5, "\(control) fits the screen: \(frame)")
            }
        }
    }

    // MARK: Level

    /// The simulator draws a UI test's screen light whatever the setting: here dark mode is drawn too.
    @Test("The level of a language is the person's own value: grey, not the colour of a button", arguments: [
        UIUserInterfaceStyle.light, .dark,
    ])
    func levelOfALanguageIsGrey(style: UIUserInterfaceStyle) throws {
        let pixels = try Pixels(of: Form { ProficiencyPicker(proficiency: .constant("native"), sharesItsRow: false) }, in: style)
        #expect(
            pixels.mostColourful.chroma < 0.12,
            "The level shows a colour in \(style.name): \(pixels.mostColourful.hex), as a button does")
        #expect(pixels.brightest - pixels.darkest > 0.5, "The level stands out from its background in \(style.name)")
    }

    // MARK: Helpers

    private func open(
        _ cv: SeededCV, in shape: ScreenShape = .longForm,
        _ body: (ScreenInProcess, EditorViewModel) async throws -> Void
    ) async throws {
        try await ShellInProcess.show([cv], in: shape) { app in
            let editor = try await app.openFirst()
            try await body(app.screen, editor)
        }
    }

    /// The field that holds `text` is as tall as the text, which takes more than `lines` lines.
    private static func showsWhole(
        _ text: String, over lines: CGFloat, on screen: ScreenInProcess,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let field = { textViews(under: screen.window).first { $0.text == text } }
        try await screen.wait("A field that wraps holds “\(text)”", sourceLocation: sourceLocation) {
            (field()?.bounds.height ?? 0) > 0
        }
        // Where the last line ends, once the text is laid out: the size that fits a view also counts the empty room
        // under that line, which a field doesn't need
        let height = { (view: UITextView) -> CGFloat? in
            guard let layout = view.textLayoutManager else { return nil }
            layout.ensureLayout(for: layout.documentRange)
            return view.textContainerInset.top + layout.usageBoundsForTextContainer.maxY
        }
        // The text comes first, and the field grows with it at the next layout
        try await screen.wait("The field grows to the whole of “\(text)”", sourceLocation: sourceLocation) {
            field().map { view in height(view).map { view.bounds.height >= $0 - 1 } ?? false } ?? false
        }
        let view = try #require(field(), sourceLocation: sourceLocation)
        let line = try #require(view.font, sourceLocation: sourceLocation).lineHeight
        let needed = try #require(height(view), sourceLocation: sourceLocation)
        #expect(
            needed > line * (lines + 0.5), "“\(text)” takes more than \(lines) lines",
            sourceLocation: sourceLocation)
    }

    private static func textViews(under view: UIView) -> [UITextView] {
        ((view as? UITextView).map { [$0] } ?? []) + view.subviews.flatMap(textViews(under:))
    }

    /// The fields and the buttons of a row, as they stand and not as VoiceOver reads them.
    private static func controls(under view: UIView) -> [UIView] {
        if view is UIControl || view is UITextView { return [view] }
        return view.subviews.flatMap(controls(under:))
    }

    /// The page pushed last. The form it covers stays in the window, slid to the left.
    private static func pageInFront(on screen: ScreenInProcess) -> UIView? {
        screen.window.rootViewController
            .map(navigation(under:))?.last { $0.viewControllers.count > 1 }?.topViewController?.view
    }

    private static func navigation(under controller: UIViewController) -> [UINavigationController] {
        let own = (controller as? UINavigationController).map { [$0] } ?? []
        return own + controller.children.flatMap(navigation(under:))
    }

    private static func cells(under view: UIView) -> [UICollectionViewCell] {
        if let cell = view as? UICollectionViewCell { return [cell] }
        return view.subviews.flatMap(cells(under:))
    }

    /// The frame of the control named `start`, the lowest of that name: a page's bar can carry the name of its first
    /// field.
    private static func place(of start: String, on screen: ScreenInProcess) -> CGRect {
        place(of: start, under: screen.front)
    }

    private static func place(of start: String, under view: UIView) -> CGRect {
        VoiceOverTree.elements(under: view)
            .filter { ($0.accessibilityLabel ?? "").hasPrefix(start) }
            .map(\.accessibilityFrame)
            .max { $0.minY < $1.minY } ?? .zero
    }

    /// `line`, a field of one line in the same card, gives the row's width.
    private static func isOneRow(
        month: String, year: String, beside line: String, on screen: ScreenInProcess,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let first = place(of: month, on: screen)
        let second = place(of: year, on: screen)
        let row = place(of: line, on: screen)
        #expect(!first.isEmpty && !second.isEmpty && !row.isEmpty, "All three show", sourceLocation: sourceLocation)
        #expect(
            abs(first.midY - second.midY) < 2, "\(month) \(first), \(year) \(second)",
            sourceLocation: sourceLocation)
        #expect(
            first.height < max(second.height, 44) + 12, "\(month) stays on one line: \(first), \(year) \(second)",
            sourceLocation: sourceLocation)
        #expect(first.maxX <= second.minX + 0.5, "\(month) stands before \(year)", sourceLocation: sourceLocation)
        #expect(
            first.minX > row.minX + row.width / 3, "\(month) \(first) is at the trailing side of \(row)",
            sourceLocation: sourceLocation)
        #expect(
            second.maxX > row.maxX - 16, "\(year) \(second) ends at the far side of \(row)",
            sourceLocation: sourceLocation)
    }
}
#endif
