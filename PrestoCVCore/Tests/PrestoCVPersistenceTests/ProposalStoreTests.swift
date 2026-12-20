import Testing
import Foundation
import PrestoCVDomain
import PrestoCVApplication
@testable import PrestoCVPersistence
import PrestoCVCoreTestSupport

// MARK: A CV the coach filled

private let hash = String(repeating: "0123456789abcdef", count: 4)
private let years = LineSlot.counted("years", one: "anno", other: "anni")

private func line(_ id: String, source: String = "model") -> TradeLine { TradeLine(id: LineID(id)!, source: source)! }

private func proposal(_ id: String, _ place: ProposalPlace, _ pieces: [ProposalPiece], label: ProposalLabel = .typicalOfTheTrade,
                      state: ProposalState = .open) -> LineProposal {
    LineProposal(line: line(id), form: FormHash(hash)!, place: place, pieces: pieces, label: label, state: state)!
}

/// A CV with every kind of the coach's lines: open proposals with a number gap and none, a removed one with a gap,
/// three confirmed lines (a summary sentence with an answer, a skill, a duty), and marks of both new origins.
private func coachedCV() throws -> CV {
    var cv = CV(id: id1, personal: PersonalDetails(fullName: "Ada", summary: "Cuoca."),
                sections: CVSections(experiences: [Experience(role: "Cuoca", company: "Trattoria Rossi")], skills: [Skill(name: "HACCP")]))
    let job = try #require(cv.sections.experiences.first?.id), skill = try #require(cv.sections.skills.first?.id)
    let onet = line("k1", source: "https://www.onetonline.org/link/summary/35-2014.00")
    let marks: [ValuePlace: ValueOrigin] = [.entry(.experienceRole, job): .answered, .entry(.experienceCompany, job): .answered,
                                            .entry(.skillName, skill): .trade(onet)]
    try cv.setDraft(DraftBlock(origins: marks, notPlaced: [], proposals: [
        proposal("r1", .experience(job), [.text("Capo partita da "), .gap(years), .text(".")]),
        proposal("r2", .experience(job), [.text("Cucina per "), .gap(.plain("employer")), .text(".")], state: .removed),
        proposal("sj1", .summary, [.text("Lavoro in cucina da "), .answer(years, "10"), .text(".")], label: .fromAnswers),
        proposal("k3", .skills, [.text("Gestione delle scorte")]),
        proposal("r4", .experience(job), [.text("Preparazione dei pasti.")]),
    ]))
    for id in ["sj1", "k3", "r4"] { try cv.confirm(line: LineID(id)!) }
    return cv
}

// MARK: Stored drafts of version 2

/// A schema-2 file whose summary and job (id 7) hold the lines the default record and proposal name, and `draft`.
private func coachFile(draft: String) -> String {
    let job = #"{"id":7,"role":"Cuoca","company":"Trattoria","location":"","description":"Primi piatti.","current":false}"#
    return fileJSON(version: 2, personal: personal("summary", #""Cuoca.\nLavoro in cucina da 10 anni.""#),
                    sections: ["experiences": "[\(job)]", "skills": #"[{"id":8,"name":"HACCP"}]"#],
                    extra: #","draft":\#(draft)"#)
}

private func stored(line: String = "r1", source: String = "model", form: String = hash,
                    place: String = #""place":"experiences","entry":7"#,
                    pieces: String = #"[{"text":"Capo partita da "},{"slot":"years","one":"anno","other":"anni"},{"text":"."}]"#,
                    label: String = "trade", state: String = "open") -> String {
    #"{"line":"\#(line)","source":"\#(source)","form":"\#(form)",\#(place),"pieces":\#(pieces),"label":"\#(label)","state":"\#(state)"}"#
}

private let answeredPieces = #"[{"text":"Lavoro in cucina da "},{"slot":"years","one":"anno","other":"anni","answer":"10"},{"text":"."}]"#

private func record(line: String = "sj1", place: String = #""place":"summary""#, pieces: String = answeredPieces,
                    text: String = "Lavoro in cucina da 10 anni.") -> String {
    #"{"line":"\#(line)","source":"model","form":"\#(hash)",\#(place),"pieces":\#(pieces),"label":"answers","text":"\#(text)"}"#
}

private func lines(proposals: [String] = [stored()], records: [String] = [record()], origins: [String] = []) -> String {
    #"{"version":2,"origins":[\#(origins.joined(separator: ","))],"notPlaced":[],"#
        + #""proposals":[\#(proposals.joined(separator: ","))],"records":[\#(records.joined(separator: ","))]}"#
}

private func mark(_ origin: String) -> String { #"{"field":"personal.fullName","origin":\#(origin)}"# }

/// Drafts of version 2 that make the file corrupt, each with its reason: every value of a line as its value object
/// makes it, a place the CV has, each line once, and a record of the text its line prints and the content holds.
let corruptLines: [(draft: String, reason: String)] = [
    (lines(proposals: [stored(label: "maybe")]), "draft proposal"),
    (lines(proposals: [stored(state: "done")]), "draft proposal"),
    (lines(proposals: [stored(form: "ABC")]), "draft proposal"),
    (lines(proposals: [stored(form: String(repeating: "A", count: 64))]), "draft proposal"),
    (lines(proposals: [stored(line: "")]), "draft proposal"),
    (lines(proposals: [stored(source: #"a\tb"#)]), "draft proposal"),
    (lines(proposals: [stored(pieces: "[]")]), "draft proposal"),
    (lines(proposals: [stored(pieces: "[{}]")]), "draft proposal"),
    (lines(proposals: [stored(pieces: #"[{"text":"a","slot":"b"}]"#)]), "draft proposal"),
    (lines(proposals: [stored(pieces: #"[{"text":"a","answer":"b"}]"#)]), "draft proposal"),
    (lines(proposals: [stored(pieces: #"[{"slot":"years","one":"anno"}]"#)]), "draft proposal"),
    (lines(proposals: [stored(pieces: #"[{"text":"Due\nrighe"}]"#)]), "draft proposal"),
    (lines(proposals: [stored(pieces: #"[{"slot":"employer","answer":" "}]"#)]), "draft proposal"),
    (lines(proposals: [stored(place: #""place":"education","entry":7"#)]), "draft place"),
    (lines(proposals: [stored(place: #""place":"summary","entry":7"#)]), "draft place"),
    (lines(proposals: [stored(place: #""place":"experiences""#)]), "draft place"),
    (lines(proposals: [stored(place: #""place":"experiences","entry":0"#)]), "draft place"),
    (lines(proposals: [stored(place: #""place":"experiences","entry":9"#)]), "draft place"),
    (lines(proposals: [stored(place: #""place":"experiences","entry":8"#)]), "draft place"),
    (lines(proposals: [stored(), stored()]), "draft duplicate line"),
    (lines(proposals: [stored(line: "sj1")]), "draft duplicate line"),
    (lines(records: [record(), record()]), "draft duplicate line"),
    (lines(records: [record(pieces: #"[{"text":"Lavoro in cucina da "},{"slot":"years","one":"anno","other":"anni"}]"#)]),
     "draft record"),
    (lines(records: [record(text: "Lavoro in cucina.")]), "draft record"),
    (lines(records: [record(place: #""place":"skills""#)]), "draft record"),
    (lines(records: [record(place: #""place":"experiences","entry":7"#)]), "draft record"),
    (lines(origins: [mark(#"{"kind":"trade","line":"r1"}"#)]), "draft origin"),
    (lines(origins: [mark(#"{"kind":"trade","line":"","source":"model"}"#)]), "draft origin"),
    (lines(origins: [mark(#"{"kind":"imported","line":"r1"}"#)]), "draft origin"),
    (lines(origins: [mark(#"{"kind":"answered","source":"model"}"#)]), "draft origin"),
    (lines(origins: [mark(#"{"kind":"fitted"}"#)]), "draft origin"),
    (lines(proposals: (0...500).map { stored(line: "r\($0)") }), "size limits"),
    (lines(proposals: [stored(pieces: #"[{"text":"\#(String(repeating: "x", count: 10_001))"}]"#)]), "size limits"),
    (lines(proposals: [], records: []), "draft empty"),
]

@Suite("ADR 0036 · the coach's lines in the stored file: draft version 2")
struct ProposalStoreTests {
    @Test("proposals, records and the coach's origins survive a save and a load, and an update keeps them")
    func roundTrip() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let cv = try coachedCV()
        let r = repo(dir)
        var saved = try await r.create(cv)
        #expect(try await r.load(cv.id).draft == cv.draft)
        saved.rename("Cuoca")
        _ = try await r.update(saved)
        let back = try await r.load(cv.id)
        #expect(back.draft == cv.draft && back.sections == cv.sections && back.personal == cv.personal)
        #expect(back.openProposals == ProposalCounts(open: 1, waitingForAnswer: 1, confirmed: 3, removed: 1))
    }

    @Test("the draft is written in version 2, with its keys sorted: the same draft is always the same bytes")
    func writtenForm() throws {
        var cv = CV(id: id1, personal: PersonalDetails(fullName: "Ada", summary: "Cuoca."),
                    sections: CVSections(experiences: [Experience(role: "Cuoca", company: "Trattoria")]))
        let job = try #require(cv.sections.experiences.first?.id)
        try cv.setDraft(DraftBlock(origins: [.entry(.experienceRole, job): .answered], notPlaced: [], proposals: [
            proposal("r1", .experience(job), [.text("Capo partita da "), .gap(years), .text(".")]),
            proposal("sj1", .summary, [.text("Lavoro in cucina da "), .answer(years, "10"), .text(".")], label: .fromAnswers),
        ]))
        try cv.confirm(line: LineID("sj1")!)
        let stored = cv.stored(revision: 1, at: Date(timeIntervalSince1970: 0))
        let data = try CVFileV2(stored, createdAt: Date(timeIntervalSince1970: 0), updatedAt: Date(timeIntervalSince1970: 0)).encoded()
        let expected = #""draft":{"notPlaced":[],"origins":[{"entry":1,"field":"experiences.role","origin":{"kind":"answered"}}],"#
            + #""proposals":[{"entry":1,"form":"\#(hash)","label":"trade","line":"r1","#
            + #""pieces":[{"text":"Capo partita da "},{"one":"anno","other":"anni","slot":"years"},{"text":"."}],"#
            + #""place":"experiences","source":"model","state":"open"}],"#
            + #""records":[{"form":"\#(hash)","label":"answers","line":"sj1","#
            + #""pieces":[{"text":"Lavoro in cucina da "},{"answer":"10","one":"anno","other":"anni","slot":"years"},{"text":"."}],"#
            + #""place":"summary","source":"model","text":"Lavoro in cucina da 10 anni."}],"version":2}"#
        let written = String(decoding: data, as: UTF8.self)
        #expect(written.contains(expected), "\(written)")
        #expect(try decodeV2(written).draft == cv.draft)
    }

    @Test("a stored proposal under its job and a record held by the summary read as they were written")
    func storedLinesRead() throws {
        let cv = try decodeV2(coachFile(draft: lines()))
        let job = try #require(EntryID(7))
        let proposal = try #require(cv.draft?.proposals.first)
        #expect(proposal.place == .experience(job) && proposal.hasEmptyGap && proposal.state == .open && proposal.label == .typicalOfTheTrade)
        #expect(cv.draft?.records.map(\.text) == ["Lavoro in cucina da 10 anni."])
        #expect(cv.openProposals == ProposalCounts(open: 1, waitingForAnswer: 1, confirmed: 1, removed: 0))
    }

    @Test("every invalid value of a stored line is corrupt, with its reason, never defaulted or normalised",
          arguments: corruptLines)
    func corruptLine(draft: String, reason: String) {
        #expect(throws: CVFileV1.Invalid(reason: reason)) { try decodeV2(coachFile(draft: draft)) }
    }

    @Test("a draft of version 2 without its proposals or its records, or with either null, is not a CV file")
    func requiredLists() throws {
        let missing = [#"{"version":2,"origins":[],"notPlaced":[{"text":"Chess"}],"records":[]}"#,
                       #"{"version":2,"origins":[],"notPlaced":[{"text":"Chess"}],"proposals":[]}"#,
                       #"{"version":2,"origins":[],"notPlaced":[{"text":"Chess"}],"proposals":null,"records":[]}"#]
        for draft in missing {
            #expect(try read(coachFile(draft: draft)) == .failure(.corrupt("not a CV file")), "\(draft)")
        }
    }

    @Test("a draft of version 1 knows only the import's origin, and reads past keys named like the coach's lists")
    func version1Draft() throws {
        let answered = #"{"version":1,"origins":[\#(mark(#"{"kind":"answered"}"#))],"notPlaced":[]}"#
        #expect(throws: CVFileV1.Invalid(reason: "draft origin")) { try decodeV2(coachFile(draft: answered)) }
        let withLists = #"{"version":1,"origins":[],"notPlaced":[{"text":"Chess"}],"proposals":[{"line":1}],"records":7}"#
        let cv = try decodeV2(coachFile(draft: withLists))
        #expect(cv.draft?.proposals.isEmpty == true && cv.draft?.records.isEmpty == true && cv.draft?.notPlaced.count == 1)
    }

    @Test("a file with an unknown draft version is upgradeRequired: listed, never decoded, the same after list, load, update, delete")
    func unknownDraftVersion() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let r = repo(dir)
        let name = fileName(id1), file = dir.appendingPathComponent(name)
        let newer = coachFile(draft: #"{"version":3,"lines":[{"line":"r1"}]}"#)
        try Data(newer.utf8).write(to: file)
        let upgrade = RepositoryError.upgradeRequired(file: name, version: 3)
        #expect(try await r.list() == CVListing(cvs: [], issues: [.upgradeRequired(file: name, version: 3)]))
        await #expect(throws: upgrade) { _ = try await r.load(id1) }
        let stored = named("A").stored(revision: 1, at: Date(timeIntervalSince1970: 0))
        await #expect(throws: upgrade) { _ = try await r.update(stored) }
        await #expect(throws: upgrade) { try await r.delete(id1, revision: 1) }
        #expect(try String(contentsOf: file, encoding: .utf8) == newer)
    }

    @Test("the coach's lines fit the store's limits: a CV with them is refused only as any other text that does not fit")
    func oversizedLine() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let r = repo(dir)
        let v1 = try await r.create(try coachedCV())
        var cv = v1
        let draft = try #require(cv.draft)
        let long = proposal("r9", .summary, [.text(String(repeating: "x", count: 10_001))])
        try cv.setDraft(draft.adding(long))
        await #expect(throws: RepositoryError.wouldNotReadBack(file: fileName(id1))) { _ = try await r.update(cv) }
        #expect(try await r.load(id1) == v1)
    }
}

private extension DraftBlock {
    func adding(_ proposal: LineProposal) -> DraftBlock {
        DraftBlock(origins: origins, notPlaced: notPlaced, proposals: proposals + [proposal], records: records)
    }
}
