#if os(iOS)
import PrestoCVPresentation
import Testing
import UIKit

/// The editor of the complete CV of each screenshot language, which `LaunchSeed` writes as the files of a store: every
/// section shows a value of the CV's own data. A section the app dropped or read differently fails on a value, not on
/// a count.
@MainActor
@Suite("Editor languages: the CV of each screenshot language reads whole", .keyboardToItself)
struct EditorLanguagesTests {
    @Test("Every section of the form shows what the CV was built with", arguments: ScreenshotLanguage.allCases)
    func everySectionReads(_ language: ScreenshotLanguage) async throws {
        let cv = language.cv(saved: .now)
        try await ShellInProcess.show([], files: try files(of: cv), in: .longForm) { app in
            let editor = try await app.openFirst()
            // The card comes first: the form can still be laying out the sections under it, the interests last
            let interest = try #require(cv.interests.first)
            try await app.screen.wait("The form shows its last section") {
                app.screen.text(in: label("interest")) == interest
            }
            expect(
                [
                    ("summary", cv.personal.summary), ("skill", try #require(cv.skills.first).name),
                    ("interest", interest),
                ], on: app.screen)
            try await app.screen.openDetails(of: editor)
            let person = cv.personal
            expect(
                [
                    ("title", cv.title), ("fullName", person.fullName),
                    ("professionalTitle", person.professionalTitle), ("email", person.email),
                    ("phone", person.phone), ("location", person.location), ("website", person.website),
                ], on: app.screen)
            try await app.screen.leaveDetails(of: editor)
            for entry in try entries(of: cv) {
                try await check(entry, on: app.screen, editor: editor)
            }
        }
    }

    private func expect(_ fields: [(name: String, value: String)], on screen: ScreenInProcess) {
        for (name, value) in fields {
            #expect(screen.text(in: label(name)) == value, "\(name)")
        }
    }

    // MARK: The entries that open on a page

    /// The first entry of a section: the texts its row reads, and the fields of its page with their values.
    private struct Entry {
        let row: [String]
        /// Texts of the section's second entry, whose row is read after this one; nil when the section has one entry.
        var next: [String]?
        let fields: [(name: String, value: String)]
    }

    private func entries(of cv: SeedCV) throws -> [Entry] {
        let job = try #require(cv.experiences.first)
        let study = try #require(cv.education.first)
        let studyYears = [study.start.year, study.end?.year].compactMap { $0 }.map(String.init)
        let language = try #require(cv.languages.first)
        let certification = try #require(cv.certifications.first)
        let profile = try #require(cv.profiles.first)
        return [
            Entry(
                row: [job.role, job.company, job.location, String(job.start.year)],
                next: cv.experiences.dropFirst().first.map { [$0.role, $0.company] },
                fields: [("role", job.role), ("company", job.company), ("location", job.location)]),
            Entry(
                row: [study.degree, study.school] + studyYears,
                fields: [("degree", study.degree), ("school", study.school)]),
            Entry(
                row: [language.language], next: cv.languages.dropFirst().first.map { [$0.language] },
                fields: [("language", language.language)]),
            Entry(
                row: [certification.name, certification.issuer, String(certification.issued.year)],
                fields: [
                    ("certification", certification.name), ("issuer", certification.issuer),
                    ("link", certification.link),
                ]),
            Entry(
                row: [profile.platform, profile.link],
                fields: [("platform", profile.platform), ("link", profile.link)]),
        ]
    }

    /// The row reads every text of the entry before the row of the next one, its page opens with each field holding its
    /// value, and closing it goes back to the form.
    private func check(_ entry: Entry, on screen: ScreenInProcess, editor: EditorViewModel) async throws {
        let start = try #require(entry.row.first)
        let names = screen.names
        let place = try #require(Self.row(reading: entry.row, in: names), "No row reads \(entry.row) among \(names)")
        let row = names[place]
        if let next = entry.next {
            let nextPlace = try #require(Self.row(reading: next, in: names), "No row reads \(next) among \(names)")
            #expect(place < nextPlace, "\(start) is the first of its section")
        }
        try screen.tap(row)
        let first = try #require(entry.fields.first)
        try await screen.wait("The page of \(start) opens") {
            screen.text(in: label(first.name)) == first.value
        }
        #expect(editor.openedEntry != nil)
        for field in entry.fields {
            #expect(screen.text(in: label(field.name)) == field.value, "\(field.name) of \(start)")
        }
        editor.closeEntry()
        try await screen.wait("The form is back") { screen.names.contains(row) }
    }

    /// The place of the first name that starts with the first of `texts` and holds them all.
    private static func row(reading texts: [String], in names: [String]) -> Int? {
        names.firstIndex { name in
            name.hasPrefix(texts.first ?? "") && texts.allSatisfy { name.contains($0) }
        }
    }

    /// The files of a store that holds `cv` alone, by name, as the launch seed of the UI tests carries them.
    private func files(of cv: SeedCV) throws -> [String: String] {
        let argument = try #require(LaunchSeed.arguments([cv]).last)
        let seed = try #require(Data(base64Encoded: argument))
        return try JSONDecoder().decode([String: String].self, from: seed)
    }

    private func label(_ field: String) -> String {
        String(localized: String.LocalizationValue("editor.field." + field))
    }
}
#endif
