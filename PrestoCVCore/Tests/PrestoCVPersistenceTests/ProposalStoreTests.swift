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

// MARK: Stored drafts

/// A schema-2 file whose summary and job (id 7) hold the lines the default record and proposal name, and `draft`.
private func coachFile(draft: String, summary: String = #"Cuoca.\nLavoro in cucina da 10 anni."#) -> String {
    let job = #"{"id":7,"role":"Cuoca","company":"Trattoria","location":"","description":"Primi piatti.","current":false}"#
    return fileJSON(version: 2, personal: personal("summary", #""\#(summary)""#),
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

private func lines(proposals: [String] = [stored()], records: [String] = [record()], origins: [String] = [],
                   handled: [String] = [], decisions: [String]? = nil, version: Int = 2) -> String {
    #"{"version":\#(version),"origins":[\#(origins.joined(separator: ","))],"notPlaced":[],"#
        + #""proposals":[\#(proposals.joined(separator: ","))],"records":[\#(records.joined(separator: ","))],"#
        + #""handled":[\#(handled.joined(separator: ","))]"#
        + (decisions.map { #","decisions":[\#($0.joined(separator: ","))]"# } ?? "") + "}"
}

/// A decision on "Cuoca.", the summary's own line, or on another text.
private func decision(field: String = #""field":"personal.summary""#, written: String = "cuoca",
                      proposal: String? = "Cuoca.", text: String = "Cuoca.", endMeant: Bool = false,
                      line: Int? = 0) -> String {
    #"{\#(field),"# + (line.map { #""line":\#($0),"# } ?? "")
        + #""written":"\#(written)","# + (proposal.map { #""proposal":"\#($0)","# } ?? "")
        + #""text":"\#(text)","endMeant":\#(endMeant)}"#
}

private let correctedMark = mark(#"{"kind":"corrected"}"#, on: "personal.summary")

private func mark(_ origin: String, on field: String = "personal.fullName") -> String {
    #"{"field":"\#(field)","origin":\#(origin)}"#
}

private let composedMark = mark(#"{"kind":"composed"}"#, on: "personal.summary")

/// Drafts that make the file corrupt, each with its reason: every value of a line as its value object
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
    (lines(origins: [mark(#"{"kind":"composed"}"#)], version: 3), "draft origin"),
    (lines(origins: [mark(#"{"kind":"composed","line":"r1"}"#, on: "personal.summary")], version: 3), "draft origin"),
    (lines(origins: [composedMark]), "draft origin"),
    (lines(handled: [#""""#]), "draft handled line"),
    (lines(handled: [#""r\nr""#]), "draft handled line"),
    (lines(handled: [#""r7""#, #""r7""#]), "draft duplicate line"),
    (lines(handled: [#""sj1""#]), "draft duplicate line"),
    (lines(records: [record(text: #"Lavoro\tin cucina"#)]), "draft record"),
    (lines(proposals: [], records: [], handled: (0...500).map { #""h\#($0)""# }), "size limits"),
    (lines(proposals: (0...500).map { stored(line: "r\($0)") }), "size limits"),
    (lines(proposals: [stored(pieces: #"[{"text":"\#(String(repeating: "x", count: 10_001))"}]"#)]), "size limits"),
    (lines(proposals: [], records: []), "draft empty"),
    (lines(proposals: [], records: [], decisions: [], version: 4), "draft empty"),
    (lines(origins: [correctedMark], version: 3), "draft origin"),
    (lines(origins: [mark(#"{"kind":"corrected"}"#)], decisions: [], version: 4), "draft origin"),
    (lines(origins: [mark(#"{"kind":"corrected","line":"r1"}"#, on: "personal.summary")], decisions: [], version: 4),
     "draft origin"),
    (lines(decisions: [decision(proposal: "cuoca")], version: 4), "draft decision"),
    (lines(decisions: [decision(line: 1)], version: 4), "draft decision"),
    (lines(decisions: [decision(line: -1)], version: 4), "draft decision"),
    (lines(decisions: [decision(line: 2)], version: 4), "draft decision"),
    (lines(decisions: [decision(proposal: nil)], version: 4), "draft decision"),
    (lines(decisions: [decision(proposal: nil, endMeant: true)], version: 4), "draft decision"),
    (lines(decisions: [decision(written: " cuoca")], version: 4), "draft decision"),
    (lines(decisions: [decision(proposal: "")], version: 4), "draft decision"),
    (lines(decisions: [decision(written: "cuoca", text: "Cuoco.")], version: 4), "draft decision"),
    (lines(decisions: [decision(), decision()], version: 4), "draft decision"),
    (lines(decisions: [decision(text: "Lavoro in cucina da 10 anni.")], version: 4), "draft decision"),
    (lines(decisions: [decision(field: #""field":"personal.fullName""#)], version: 4), "draft decision"),
    (lines(decisions: [decision(field: #""field":"experiences.description","entry":9"#)], version: 4),
     "draft decision"),
    (lines(decisions: [decision(field: #""field":"skills.name","entry":8"#)], version: 4), "draft decision"),
    (lines(decisions: (0...500).map { decision(written: "c\($0)") }, version: 4), "size limits"),
    (lines(decisions: [decision(written: String(repeating: "x", count: 10_001))], version: 4), "draft decision"),
]

@Suite("ADR 0036 · the coach's lines in the stored file: draft versions 2 to 4")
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

    @Test("a confirmed line taken back is saved and reads back as it was: a summary sentence, a duty and a skill",
          arguments: ["sj1", "r4", "k3"])
    func unconfirmedLineReadsBack(id: String) async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let line = try #require(LineID(id))
        var cv = try await SaveCV(repository: repo(dir))(try coachedCV())
        try cv.unconfirm(line: line)
        let saved = try await SaveCV(repository: repo(dir))(cv)
        #expect(try await repo(dir).load(cv.id) == saved)
        #expect(saved.draft?.proposals.contains { $0.line.id == line } == true)
        #expect(saved.draft?.handled.contains(line) == false)
    }

    @Test("a line confirmed again once taken back is saved and reads back: a summary sentence, a duty and a skill",
          arguments: ["sj1", "r4", "k3"])
    func reconfirmedLineReadsBack(id: String) async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let line = try #require(LineID(id))
        var cv = try coachedCV()
        try cv.unconfirm(line: line)
        try cv.confirm(line: line)
        let saved = try await SaveCV(repository: repo(dir))(cv)
        #expect(try await repo(dir).load(cv.id) == saved)
        #expect(saved.draft?.records.contains { $0.line.id == line } == true)
        #expect(saved.draft?.handled.contains(line) == false)
    }

    @Test("a draft the reader would refuse is never written: the save rule refuses it, and so does the store")
    func invalidDraftIsNeverWritten() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let cv = lineTwice()
        await #expect(throws: AuthoringError.draftNotValid) { _ = try await SaveCV(repository: repo(dir))(cv) }
        let refused = RepositoryError.wouldNotReadBack(file: fileName(id1))
        await #expect(throws: refused) { _ = try await repo(dir).create(cv) }
        #expect(try await repo(dir).list() == CVListing(cvs: [], issues: []))
    }

    @Test("with no composed profile the draft is written in version 2, with its keys sorted: the same draft, the same bytes")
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
        let expected = #""draft":{"handled":[],"notPlaced":[],"#
            + #""origins":[{"entry":1,"field":"experiences.role","origin":{"kind":"answered"}}],"#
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

    @Test("the mark of a composed profile is stored in version 3, on the summary, and reads back")
    func composedMarkIsStored() throws {
        let cv = try decodeV2(coachFile(draft: lines(origins: [composedMark], version: 3)))
        #expect(cv.draft?.origins == [.personal(.summary): .composed])
        let day = Date(timeIntervalSince1970: 0)
        let written = String(decoding: try CVFileV2(cv, createdAt: day, updatedAt: day).encoded(), as: UTF8.self)
        #expect(written.contains(#""origins":[{"field":"personal.summary","origin":{"kind":"composed"}}]"#))
        #expect(written.contains(#""version":3}"#))
        #expect(try decodeV2(written).draft == cv.draft)
    }

    @Test("a line ticked inside a profile is stored in version 3 while it stands there, and version 2 refuses it")
    func lineInsideAProfile() throws {
        let profile = "Cuoca. Lavoro in cucina da 10 anni. Libera subito."
        let refused = CVFileV1.Invalid(reason: "draft record")
        #expect(throws: refused) { _ = try decodeV2(coachFile(draft: lines(), summary: profile)) }
        // The mark of the profile is gone, as after an edit of the person
        var cv = try decodeV2(coachFile(draft: lines(version: 3), summary: profile))
        #expect(cv.draft?.records.map(\.text) == ["Lavoro in cucina da 10 anni."] && cv.draft?.origins == [:])
        let day = Date(timeIntervalSince1970: 0)
        func written(_ cv: CV) throws -> String {
            String(decoding: try CVFileV2(cv, createdAt: day, updatedAt: day).encoded(), as: UTF8.self)
        }
        #expect(try written(cv).contains(#""version":3}"#))
        #expect(try decodeV2(written(cv)).draft == cv.draft)
        try cv.unconfirm(line: try #require(LineID("sj1")))
        #expect(cv.personal.summary == "Cuoca. Libera subito.")
        #expect(try written(cv).contains(#""version":2}"#))
    }

    @Test("a version 3 file that has nothing of a composed profile opens, and is written in version 2")
    func versionThreeForNothing() throws {
        let cv = try decodeV2(coachFile(draft: lines(version: 3)))
        let day = Date(timeIntervalSince1970: 0)
        let written = String(decoding: try CVFileV2(cv, createdAt: day, updatedAt: day).encoded(), as: UTF8.self)
        #expect(written.contains(#""version":2}"#) && cv.draft?.records.count == 1)
    }

    // MARK: Version 4, the decisions on the person's texts (#993)

    /// `cv` as the store writes it.
    private func written(_ cv: CV) throws -> String {
        let day = Date(timeIntervalSince1970: 0)
        return String(decoding: try CVFileV2(cv, createdAt: day, updatedAt: day).encoded(), as: UTF8.self)
    }

    @Test("a decision and the mark of a corrected text are stored in version 4, with the text as it was written")
    func decisionsAreStored() throws {
        let ends = decision(field: #""field":"experiences.description","entry":7"#, written: "Primi piatti.",
                            proposal: nil, text: "Primi piatti.", endMeant: true)
        let file4 = lines(origins: [correctedMark], decisions: [decision(), ends], version: 4)
        let cv = try decodeV2(coachFile(draft: file4))
        let draft = try #require(cv.draft), job = try #require(EntryID(7))
        #expect(draft.origins == [.personal(.summary): .corrected])
        #expect(draft.decisions.map(\.place) == [.personal(.summary), .entry(.experienceDescription, job)])
        #expect(draft.decisions.map(\.written) == ["cuoca", "Primi piatti."])
        #expect(draft.decisions.map(\.kind) == [.used, .endMeant])
        let file = try written(cv)
        #expect(file.contains(#""decisions":[{"endMeant":false,"field":"personal.summary","line":0,"#
            + #""proposal":"Cuoca.","text":"Cuoca.","written":"cuoca"},"#
            + #"{"endMeant":true,"entry":7,"field":"experiences.description","line":0,"#
            + #""text":"Primi piatti.","written":"Primi piatti."}],"handled""#), "\(file)")
        #expect(file.contains(#""origins":[{"field":"personal.summary","origin":{"kind":"corrected"}}]"#))
        #expect(file.contains(#""version":4}"#))
        #expect(try decodeV2(file).draft == draft)
        // The mark alone needs the version too: version 3 has no such mark
        let marked = try written(decodeV2(coachFile(draft: lines(origins: [correctedMark], decisions: [], version: 4))))
        #expect(marked.contains(#""version":4}"#) && marked.contains(#""decisions":[]"#))
        #expect(try decodeV2(marked).draft?.origins == [.personal(.summary): .corrected])
    }

    @Test("a decision on the second of two equal lines is read back on the second")
    func decisionOnAnEqualLine() throws {
        let file = coachFile(draft: lines(records: [], decisions: [decision(line: 1)], version: 4),
                             summary: #"Cuoca.\nCuoca."#)
        let cv = try decodeV2(file)
        #expect(cv.ownTexts { _ in false }.filter { $0.decision != nil }.map(\.line) == [1])
        #expect(try decodeV2(written(cv)).draft == cv.draft)
    }

    @Test("with no decision left the draft goes back to the version it needs, and an empty version 4 list opens")
    func backToTheVersionNeeded() throws {
        #expect(try written(decodeV2(coachFile(draft: lines(decisions: [], version: 4)))).contains(#""version":2}"#))
        var cv = try decodeV2(coachFile(draft: lines(decisions: [decision()], version: 4)))
        var details = cv.personal
        details.summary = "Cuoco. Lavoro in cucina da 10 anni."
        cv.setPersonalDetails(details)
        #expect(cv.draft?.decisions.isEmpty == true)
        #expect(try written(cv).contains(#""version":2}"#))
    }

    @Test("a version 4 draft without its decisions, or with null, is not a CV file; version 3 reads past that key")
    func requiredDecisions() throws {
        let noList = lines(version: 4), null = noList.dropLast() + #","decisions":null}"#
        let noLine = lines(decisions: [decision(line: nil)], version: 4)
        for draft in [noList, String(null), noLine] {
            #expect(try read(coachFile(draft: draft)) == .failure(.corrupt("not a CV file")), "\(draft)")
        }
        for version in [2, 3] {
            let old = try decodeV2(coachFile(draft: lines(decisions: [decision()], version: version)))
            #expect(old.draft?.decisions.isEmpty == true && old.draft?.records.count == 1)
        }
    }

    @Test("every invalid value of a stored line is corrupt, with its reason, never defaulted or normalised",
          arguments: corruptLines)
    func corruptLine(draft: String, reason: String) {
        #expect(throws: CVFileV1.Invalid(reason: reason)) { try decodeV2(coachFile(draft: draft)) }
    }

    @Test("a draft of version 2 without its proposals, records or handled lines, or with one of them null, is not a CV file")
    func requiredLists() throws {
        let start = #"{"version":2,"origins":[],"notPlaced":[{"text":"Chess"}],"#
        let missing = [#""records":[],"handled":[]}"#, #""proposals":[],"handled":[]}"#, #""proposals":[],"records":[]}"#,
                       #""proposals":null,"records":[],"handled":[]}"#, #""proposals":[],"records":[],"handled":null}"#]
            .map { start + $0 }
        for draft in missing {
            #expect(try read(coachFile(draft: draft)) == .failure(.corrupt("not a CV file")), "\(draft)")
        }
    }

    @Test("a draft of version 1 knows only the import's origin, and reads past keys named like the coach's lists")
    func version1Draft() throws {
        let answered = #"{"version":1,"origins":[\#(mark(#"{"kind":"answered"}"#))],"notPlaced":[]}"#
        #expect(throws: CVFileV1.Invalid(reason: "draft origin")) { try decodeV2(coachFile(draft: answered)) }
        let withLists = #"{"version":1,"origins":[],"notPlaced":[{"text":"Chess"}],"#
            + #""proposals":[{"line":1}],"records":7,"handled":"r1"}"#
        let cv = try decodeV2(coachFile(draft: withLists))
        #expect(cv.draft?.proposals.isEmpty == true && cv.draft?.records.isEmpty == true)
        #expect(cv.draft?.handled.isEmpty == true && cv.draft?.notPlaced.count == 1)
    }

    @Test("a file with an unknown draft version is upgradeRequired: listed, never decoded, the same after list, load, update, delete")
    func unknownDraftVersion() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let r = repo(dir)
        let name = fileName(id1), file = dir.appendingPathComponent(name)
        let newer = coachFile(draft: #"{"version":5,"lines":[{"line":"r1"}]}"#)
        try Data(newer.utf8).write(to: file)
        let upgrade = RepositoryError.upgradeRequired(file: name, version: 5)
        #expect(try await r.list() == CVListing(cvs: [], issues: [.upgradeRequired(file: name, version: 5)]))
        await #expect(throws: upgrade) { _ = try await r.load(id1) }
        let stored = named("A").stored(revision: 1, at: Date(timeIntervalSince1970: 0))
        await #expect(throws: upgrade) { _ = try await r.update(stored) }
        await #expect(throws: upgrade) { try await r.delete(id1, revision: 1) }
        #expect(try String(contentsOf: file, encoding: .utf8) == newer)
    }

    @Test("a record keeps the text that was written: the reader never compares it with what its line would print today")
    func recordKeepsTheWrittenText() throws {
        let written = "Lavoro in cucina da dieci anni."
        let file = coachFile(draft: lines(proposals: [], records: [record(text: written)]), summary: "Cuoca.\\n" + written)
        var cv = try decodeV2(file)
        let record = try #require(cv.draft?.records.first)
        #expect(record.text == written && record.proposal.text == "Lavoro in cucina da 10 anni.")
        try cv.unconfirm(line: LineID("sj1")!)
        #expect(cv.personal.summary == "Cuoca.")
    }

    @Test("a record whose text is blank, though a blank line of the summary holds it, is corrupt")
    func blankRecordText() {
        for text in ["", " "] {
            let file = coachFile(draft: lines(proposals: [], records: [record(text: text)]),
                                 summary: "Cuoca.\\n\(text)\\nCuoca.")
            #expect(throws: CVFileV1.Invalid(reason: "draft record"), "'\(text)'") { try decodeV2(file) }
        }
    }

    @Test("the coach's two origins, kept for the values the coach will write, have a stored form of their own")
    func coachOrigins() throws {
        var cv = CV(id: id1, personal: PersonalDetails(fullName: "Ada"),
                    sections: CVSections(experiences: [Experience(role: "Cuoca", company: "Trattoria")]))
        let job = try #require(cv.sections.experiences.first?.id)
        let marks: [ValuePlace: ValueOrigin] = [.entry(.experienceRole, job): .answered,
                                                .entry(.experienceCompany, job): .trade(line("k1"))]
        try cv.setDraft(DraftBlock(origins: marks, notPlaced: []))
        let stored = cv.stored(revision: 1, at: Date(timeIntervalSince1970: 0))
        let data = try CVFileV2(stored, createdAt: Date(timeIntervalSince1970: 0), updatedAt: Date(timeIntervalSince1970: 0)).encoded()
        let written = String(decoding: data, as: UTF8.self)
        let expected = #""origins":[{"entry":1,"field":"experiences.company","#
            + #""origin":{"kind":"trade","line":"k1","source":"model"}},"#
            + #"{"entry":1,"field":"experiences.role","origin":{"kind":"answered"}}]"#
        #expect(written.contains(expected), "\(written)")
        #expect(try decodeV2(written).draft == cv.draft)
    }

    @Test("handled lines survive a save and a load, and a handled line is never also proposed or recorded")
    func handledLines() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        var cv = try coachedCV()
        var sections = cv.sections
        sections.skills.removeLast()
        cv.setSections(sections)
        #expect(cv.draft?.handled == [LineID("k3")!])
        let r = repo(dir)
        _ = try await r.create(cv)
        #expect(try await r.load(cv.id).draft == cv.draft)
        let file = lines(proposals: [stored()], records: [record()], handled: [#""k3""#, #""r1""#])
        #expect(throws: CVFileV1.Invalid(reason: "draft duplicate line")) { try decodeV2(coachFile(draft: file)) }
    }

    @Test("a draft with more proposals, records, handled lines or pieces of a line than a section may hold is not saved",
          arguments: DraftSize.allCases, [CVLimits.maxEntriesPerSection + 1, CVFileV1.maxItems + 1])
    func tooManyLines(size: DraftSize, count: Int) async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let cv = try sized(size, count)
        #expect(cv.saveCheck() == .cvTooLarge)
        await #expect(throws: AuthoringError.cvTooLarge) { _ = try await SaveCV(repository: repo(dir))(cv) }
        #expect(try await repo(dir).list().cvs.isEmpty)
    }

    @Test("a word of a line over the byte limit of one text, or the draft's texts together over the CV's, are not saved")
    func tooLongLines() async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let wide = String(repeating: "é", count: CVLimits.maxTextBytes / 2 + 1)        // within the characters read
        let full = String(repeating: "a", count: CVLimits.maxTextCharacters)
        let over = CVLimits.maxTotalTextBytes / full.utf8.count + 1
        let cases = [
            try withDraft(proposals: [proposal("r1", .summary, [.text(wide)])]),
            try withDraft(proposals: [proposal("r1", .summary, [.text("Da "), .answer(years, wide)])]),
            try withDraft(proposals: (0..<over).map { proposal("r\($0)", .summary, [.text(full)]) }),
        ]
        for cv in cases {
            #expect(cv.saveCheck() == .cvTooLarge)
            await #expect(throws: AuthoringError.cvTooLarge) { _ = try await SaveCV(repository: repo(dir))(cv) }
        }
        #expect(try await repo(dir).list().cvs.isEmpty)
    }

    @Test("every draft at the limits the save rule takes is saved and reads back as it was",
          arguments: DraftSize.allCases)
    func atTheLimitsReadsBack(size: DraftSize) async throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let cv = try sized(size, CVLimits.maxEntriesPerSection)
        #expect(cv.saveCheck() == .ok)
        let saved = try await SaveCV(repository: repo(dir))(cv)
        #expect(try await repo(dir).load(cv.id) == saved)
    }

    @Test("a word at the byte limit of one text, and texts together within the CV's limit, are saved and read back")
    func longestLinesReadBack() async throws {
        let twoByte = CVLimits.maxTextBytes - CVLimits.maxTextCharacters
        let widest = String(repeating: "a", count: CVLimits.maxTextCharacters - twoByte)
            + String(repeating: "é", count: twoByte)
        #expect(widest.utf8.count == CVLimits.maxTextBytes && widest.count == CVLimits.maxTextCharacters)
        let full = String(repeating: "a", count: CVLimits.maxTextCharacters)
        let cases = [
            try withDraft(proposals: [proposal("r1", .summary, [.text(widest)])]),
            try withDraft(proposals: [proposal("r1", .summary, [.answer(years, widest)])]),
            try withDraft(proposals: (0..<CVLimits.maxTotalTextBytes / full.utf8.count).map {
                proposal("r\($0)", .summary, [.text(full)])
            }),
            try coachedCV(),
        ]
        for cv in cases {
            let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
            #expect(cv.saveCheck() == .ok)
            let saved = try await SaveCV(repository: repo(dir))(cv)
            #expect(try await repo(dir).load(cv.id) == saved)
        }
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

/// Ada's CV whose draft proposes a line it also holds as handled: a draft no operation of the domain builds, taken as
/// it is, as only a defect could.
func lineTwice(fullName: String = "Ada") -> CV {
    let twice = proposal("r1", .summary, [.text("Preparazione dei pasti.")])
    return CV(id: id1, revision: 0, createdAt: nil, updatedAt: nil, title: "",
              personal: PersonalDetails(fullName: fullName), sections: CVSections(), design: nil, language: nil,
              draft: DraftBlock(origins: [:], notPlaced: [], proposals: [twice], handled: [twice.line.id]))
}

/// Ada's CV whose draft proposes a line longer than the reader's cap of one text, as the save rule would refuse it.
func overTheCap(fullName: String = "Ada") throws -> CV {
    var cv = CV(id: id1, personal: PersonalDetails(fullName: fullName))
    try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], proposals: [
        proposal("r1", .summary, [.text(String(repeating: "x", count: CVFileV1.maxText + 1))]),
    ]))
    return cv
}

// MARK: Drafts by size

/// A list of the draft that the size limits count.
enum DraftSize: String, CaseIterable, Sendable {
    case proposals, records, handled, pieces
}

/// Ada's CV with `proposals` and `records`: the summary holds a line for each record, "Riga 0." on.
private func withDraft(proposals: [LineProposal] = [], records: Int = 0, handled: Int = 0) throws -> CV {
    let summary = (0..<records).map { "Riga \($0)." }
    var cv = CV(id: id1, personal: PersonalDetails(fullName: "Ada", summary: summary.joined(separator: "\n")))
    let confirmed = try summary.indices.map { index in
        try #require(ConfirmedLine(confirming: proposal("c\(index)", .summary, [.text(summary[index])])))
    }
    try cv.setDraft(DraftBlock(origins: [:], notPlaced: [], proposals: proposals, records: confirmed,
                               handled: (0..<handled).map { LineID("h\($0)")! }))
    return cv
}

/// Ada's CV whose draft has `count` items in the list `size`: proposals, records, handled lines, or pieces of one line.
private func sized(_ size: DraftSize, _ count: Int) throws -> CV {
    switch size {
    case .proposals: try withDraft(proposals: (0..<count).map { proposal("r\($0)", .summary, [.text("Riga \($0).")]) })
    case .records: try withDraft(records: count)
    case .handled: try withDraft(handled: count)
    case .pieces: try withDraft(proposals: [proposal("r1", .summary, Array(repeating: .text("a"), count: count))])
    }
}

private extension DraftBlock {
    func adding(_ proposal: LineProposal) -> DraftBlock {
        DraftBlock(origins: origins, notPlaced: notPlaced, proposals: proposals + [proposal], records: records)
    }
}
