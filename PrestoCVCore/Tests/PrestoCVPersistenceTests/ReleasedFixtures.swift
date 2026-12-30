import Foundation

/// CV files as the released apps wrote them (schema 1), byte for byte: the store of version 1.1.1 and that of version
/// 1.1, whose format code is the same, wrote them from the CV that `released(draft:)` in `MigrationTests` builds. They
/// are the migration's input (ADR 0045), and never change: a new released form gets a new constant. The last one is
/// the same CV in schema 2 as the test builds wrote it before projects joined the file (#851).
enum ReleasedFixtures {
    /// A CV with an entry in every section and three interests, and no draft.
    static let withoutDraft = #"{"certifications":[{"description":"Basic course","issued":{"month":6,"year":2021},"#
        + #""issuer":"Example Institute","link":"https:\/\/example.org\/aid","name":"First Aid"},"#
        + #"{"description":"","issuer":"","name":"Forklift"}],"createdAt":"2025-11-24T16:00:00Z","#
        + #""design":{"design":"modern","fonts":"classic","palette":"ocean"},"education":[{"current":false,"#
        + #""degree":"MSc Physics","description":"Thesis on optics","end":{"month":7,"#
        + #""year":2015},"school":"Example University","start":{"month":9,"year":2012}},"#
        + #"{"current":false,"degree":"BSc Physics","description":"","school":"Example College","#
        + #""start":{"year":2010}}],"experiences":[{"company":"Example Labs","current":true,"#
        + #""description":"Runs assays.","location":"Turin","role":"Engineer","start":{"month":3,"#
        + #""year":2019}},{"company":"Example Works","current":false,"description":"• Built rigs\n• Wrote reports","#
        + #""end":{"month":7,"year":2015},"location":"Milan","role":"Technician","start":{"month":9,"#
        + #""year":2012}}],"id":"5EED0001-0000-4000-8000-000000000001","interests":["Chess","#
        + #""Running","Organ"],"language":"it","languages":[{"language":"Italian","proficiency":"native"},"#
        + #"{"language":"English","proficiency":"c1"}],"personal":{"email":"ada@example.org","#
        + #""fullName":"Ada Example","location":"Turin","phone":"+39 011 555 0100","#
        + #""professionalTitle":"Engineer","summary":"Careful and curious.\nSecond line.","#
        + #""website":"https:\/\/example.org\/ada"},"profiles":[{"link":"https:\/\/example.org\/ada-code","#
        + #""platform":"GitHub"},{"link":"https:\/\/example.org\/ada-in","platform":"LinkedIn"}],"#
        + #""revision":3,"schemaVersion":1,"skills":[{"level":5,"name":"Swift"},{"name":"Soldering"},"#
        + #"{"level":3,"name":"Git"}],"title":"Released file","updatedAt":"2025-12-06T05:46:40Z"}"#

    /// The same CV with a draft: marks in the details, in every section and on two interests, and two texts
    /// not placed.
    static let withDraft = #"{"certifications":[{"description":"Basic course","issued":{"month":6,"year":2021},"#
        + #""issuer":"Example Institute","link":"https:\/\/example.org\/aid","name":"First Aid"},"#
        + #"{"description":"","issuer":"","name":"Forklift"}],"createdAt":"2025-11-24T16:00:00Z","#
        + #""design":{"design":"modern","fonts":"classic","palette":"ocean"},"draft":{"notPlaced":[{"heading":"Other","#
        + #""text":"Volunteer at the chess club\nevery Sunday"},{"text":"Driving licence B"}],"#
        + #""origins":[{"entry":0,"field":"certifications.description","origin":{"kind":"imported"}},"#
        + #"{"entry":0,"field":"certifications.issued","origin":{"kind":"imported"}},"#
        + #"{"entry":0,"field":"certifications.issuer","origin":{"kind":"imported"}},"#
        + #"{"entry":0,"field":"certifications.link","origin":{"kind":"imported"}},"#
        + #"{"entry":0,"field":"certifications.name","origin":{"kind":"imported"}},"#
        + #"{"entry":1,"field":"certifications.name","origin":{"kind":"imported"}},"#
        + #"{"entry":0,"field":"education.degree","origin":{"kind":"imported"}},{"entry":1,"#
        + #""field":"education.degree","origin":{"kind":"imported"}},{"entry":1,"field":"education.period","#
        + #""origin":{"kind":"imported"}},{"entry":1,"field":"education.school","origin":{"kind":"imported"}},"#
        + #"{"entry":1,"field":"experiences.company","origin":{"kind":"imported"}},"#
        + #"{"entry":1,"field":"experiences.description","origin":{"kind":"imported"}},"#
        + #"{"entry":1,"field":"experiences.location","origin":{"kind":"imported"}},"#
        + #"{"entry":1,"field":"experiences.period","origin":{"kind":"imported"}},{"entry":0,"#
        + #""field":"experiences.role","origin":{"kind":"imported"}},{"entry":1,"field":"experiences.role","#
        + #""origin":{"kind":"imported"}},{"entry":0,"field":"interests","origin":{"kind":"imported"}},"#
        + #"{"entry":2,"field":"interests","origin":{"kind":"imported"}},{"entry":1,"#
        + #""field":"languages.language","origin":{"kind":"imported"}},{"entry":1,"field":"languages.proficiency","#
        + #""origin":{"kind":"imported"}},{"field":"personal.email","origin":{"kind":"imported"}},"#
        + #"{"field":"personal.fullName","origin":{"kind":"imported"}},{"field":"personal.location","#
        + #""origin":{"kind":"imported"}},{"field":"personal.phone","origin":{"kind":"imported"}},"#
        + #"{"field":"personal.professionalTitle","origin":{"kind":"imported"}},{"field":"personal.summary","#
        + #""origin":{"kind":"imported"}},{"field":"personal.website","origin":{"kind":"imported"}},"#
        + #"{"entry":1,"field":"profiles.link","origin":{"kind":"imported"}},{"entry":1,"#
        + #""field":"profiles.platform","origin":{"kind":"imported"}},{"entry":0,"field":"skills.name","#
        + #""origin":{"kind":"imported"}},{"entry":2,"field":"skills.name","origin":{"kind":"imported"}}],"#
        + #""version":1},"education":[{"current":false,"degree":"MSc Physics","description":"Thesis on optics","#
        + #""end":{"month":7,"year":2015},"school":"Example University","start":{"month":9,"#
        + #""year":2012}},{"current":false,"degree":"BSc Physics","description":"","#
        + #""school":"Example College","start":{"year":2010}}],"experiences":[{"company":"Example Labs","#
        + #""current":true,"description":"Runs assays.","location":"Turin","role":"Engineer","#
        + #""start":{"month":3,"year":2019}},{"company":"Example Works","current":false,"#
        + #""description":"• Built rigs\n• Wrote reports","end":{"month":7,"year":2015},"#
        + #""location":"Milan","role":"Technician","start":{"month":9,"year":2012}}],"#
        + #""id":"5EED0001-0000-4000-8000-000000000001","interests":["Chess","Running","#
        + #""Organ"],"language":"it","languages":[{"language":"Italian","proficiency":"native"},"#
        + #"{"language":"English","proficiency":"c1"}],"personal":{"email":"ada@example.org","#
        + #""fullName":"Ada Example","location":"Turin","phone":"+39 011 555 0100","#
        + #""professionalTitle":"Engineer","summary":"Careful and curious.\nSecond line.","#
        + #""website":"https:\/\/example.org\/ada"},"profiles":[{"link":"https:\/\/example.org\/ada-code","#
        + #""platform":"GitHub"},{"link":"https:\/\/example.org\/ada-in","platform":"LinkedIn"}],"#
        + #""revision":3,"schemaVersion":1,"skills":[{"level":5,"name":"Swift"},{"name":"Soldering"},"#
        + #"{"level":3,"name":"Git"}],"title":"Released file","updatedAt":"2025-12-06T05:46:40Z"}"#

    /// The CV with its draft as the builds of main wrote it in schema 2 before a CV kept projects (PR 815 to #851; only
    /// test builds shipped it), byte for byte: no `projects` key. A CV without projects is still written so (#851).
    static let schema2BeforeProjects = #"{"certifications":[{"description":"Basic course","id":10,"issued":{"month":6,"#
        + #""year":2021},"issuer":"Example Institute","link":"https:\/\/example.org\/aid","name":"First Aid"},"#
        + #"{"description":"","id":11,"issuer":"","name":"Forklift"}],"createdAt":"2025-11-24T16:00:00Z","#
        + #""design":{"design":"modern","fonts":"classic","palette":"ocean"},"#
        + #""draft":{"notPlaced":[{"heading":"Other","text":"Volunteer at the chess club\nevery Sunday"},"#
        + #"{"text":"Driving licence B"}],"origins":[{"entry":10,"field":"certifications.description","#
        + #""origin":{"kind":"imported"}},{"entry":10,"field":"certifications.issued","origin":{"kind":"imported"}},"#
        + #"{"entry":10,"field":"certifications.issuer","origin":{"kind":"imported"}},{"entry":10,"#
        + #""field":"certifications.link","origin":{"kind":"imported"}},{"entry":10,"field":"certifications.name","#
        + #""origin":{"kind":"imported"}},{"entry":11,"field":"certifications.name","origin":{"kind":"imported"}},"#
        + #"{"entry":3,"field":"education.degree","origin":{"kind":"imported"}},{"entry":4,"#
        + #""field":"education.degree","origin":{"kind":"imported"}},{"entry":4,"field":"education.period","#
        + #""origin":{"kind":"imported"}},{"entry":4,"field":"education.school","origin":{"kind":"imported"}},"#
        + #"{"entry":2,"field":"experiences.company","origin":{"kind":"imported"}},{"entry":2,"#
        + #""field":"experiences.description","origin":{"kind":"imported"}},{"entry":2,"#
        + #""field":"experiences.location","origin":{"kind":"imported"}},{"entry":2,"field":"experiences.period","#
        + #""origin":{"kind":"imported"}},{"entry":1,"field":"experiences.role","origin":{"kind":"imported"}},"#
        + #"{"entry":2,"field":"experiences.role","origin":{"kind":"imported"}},{"field":"interests","index":0,"#
        + #""origin":{"kind":"imported"}},{"field":"interests","index":2,"origin":{"kind":"imported"}},{"entry":9,"#
        + #""field":"languages.language","origin":{"kind":"imported"}},{"entry":9,"field":"languages.proficiency","#
        + #""origin":{"kind":"imported"}},{"field":"personal.email","origin":{"kind":"imported"}},"#
        + #"{"field":"personal.fullName","origin":{"kind":"imported"}},{"field":"personal.location","#
        + #""origin":{"kind":"imported"}},{"field":"personal.phone","origin":{"kind":"imported"}},"#
        + #"{"field":"personal.professionalTitle","origin":{"kind":"imported"}},{"field":"personal.summary","#
        + #""origin":{"kind":"imported"}},{"field":"personal.website","origin":{"kind":"imported"}},{"entry":13,"#
        + #""field":"profiles.link","origin":{"kind":"imported"}},{"entry":13,"field":"profiles.platform","#
        + #""origin":{"kind":"imported"}},{"entry":5,"field":"skills.name","origin":{"kind":"imported"}},{"entry":7,"#
        + #""field":"skills.name","origin":{"kind":"imported"}}],"version":1},"education":[{"current":false,"#
        + #""degree":"MSc Physics","description":"Thesis on optics","end":{"month":7,"year":2015},"id":3,"#
        + #""school":"Example University","start":{"month":9,"year":2012}},{"current":false,"degree":"BSc Physics","#
        + #""description":"","id":4,"school":"Example College","start":{"year":2010}}],"#
        + #""experiences":[{"company":"Example Labs","current":true,"description":"Runs assays.","id":1,"#
        + #""location":"Turin","role":"Engineer","start":{"month":3,"year":2019}},{"company":"Example Works","#
        + #""current":false,"description":"• Built rigs\n• Wrote reports","end":{"month":7,"year":2015},"id":2,"#
        + #""location":"Milan","role":"Technician","start":{"month":9,"year":2012}}],"#
        + #""id":"5EED0001-0000-4000-8000-000000000001","interests":["Chess","Running","Organ"],"language":"it","#
        + #""languages":[{"id":8,"language":"Italian","proficiency":"native"},{"id":9,"language":"English","#
        + #""proficiency":"c1"}],"personal":{"email":"ada@example.org","fullName":"Ada Example","location":"Turin","#
        + #""phone":"+39 011 555 0100","professionalTitle":"Engineer","#
        + #""summary":"Careful and curious.\nSecond line.","website":"https:\/\/example.org\/ada"},"#
        + #""profiles":[{"id":12,"link":"https:\/\/example.org\/ada-code","platform":"GitHub"},{"id":13,"#
        + #""link":"https:\/\/example.org\/ada-in","platform":"LinkedIn"}],"revision":3,"schemaVersion":2,"#
        + #""skills":[{"id":5,"level":5,"name":"Swift"},{"id":6,"name":"Soldering"},{"id":7,"level":3,"#
        + #""name":"Git"}],"title":"Released file","updatedAt":"2025-12-06T05:46:40Z"}"#

    /// A CV with a draft of version 2, as every build from the coach's lines (#871) to the composed profile (#993)
    /// wrote it: an answer's mark, a proposal with a gap and a confirmed line of the summary.
    static let draftVersion2 = #"{"certifications":[],"createdAt":"1970-01-01T00:00:00Z","#
        + #""draft":{"handled":[],"notPlaced":[],"#
        + #""origins":[{"entry":1,"field":"experiences.role","origin":{"kind":"answered"}}],"#
        + #""proposals":[{"entry":1,"#
        + #""form":"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef","label":"trade","#
        + #""line":"r1","pieces":[{"text":"Capo partita da "},{"one":"anno","other":"anni","slot":"years"},"#
        + #"{"text":"."}],"place":"experiences","source":"model","state":"open"}],"#
        + #""records":[{"form":"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef","#
        + #""label":"answers","line":"sj1","pieces":[{"text":"Lavoro in cucina da "},{"answer":"10","#
        + #""one":"anno","other":"anni","slot":"years"},{"text":"."}],"place":"summary","source":"model","#
        + #""text":"Lavoro in cucina da 10 anni."}],"version":2},"education":[],"#
        + #""experiences":[{"company":"Trattoria","current":false,"description":"","id":1,"location":"","#
        + #""role":"Cuoca"}],"id":"11111111-1111-1111-1111-111111111111","interests":[],"languages":[],"#
        + #""personal":{"fullName":"Ada","location":"","professionalTitle":"","#
        + #""summary":"Cuoca.\nLavoro in cucina da 10 anni."},"profiles":[],"revision":1,"schemaVersion":2,"#
        + #""skills":[],"title":"","updatedAt":"1970-01-01T00:00:00Z"}"#

    /// A CV with a draft of version 3, as the builds from the composed profile to the corrections (#993) wrote it: the
    /// profile's mark, and a ticked line that stands inside it.
    static let draftVersion3 = #"{"certifications":[],"createdAt":"1970-01-01T00:00:00Z","#
        + #""draft":{"handled":["r7"],"notPlaced":[],"#
        + #""origins":[{"field":"personal.summary","origin":{"kind":"composed"}}],"proposals":[],"#
        + #""records":[{"form":"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef","#
        + #""label":"answers","line":"sj1","pieces":[{"text":"Lavoro in cucina."}],"place":"summary","#
        + #""source":"model","text":"Lavoro in cucina."}],"version":3},"education":[],"experiences":[],"#
        + #""id":"11111111-1111-1111-1111-111111111111","interests":[],"languages":[],"#
        + #""personal":{"fullName":"Ada","location":"","professionalTitle":"","#
        + #""summary":"Cuoca. Lavoro in cucina. Libera subito."},"profiles":[],"revision":1,"schemaVersion":2,"#
        + #""skills":[],"title":"","updatedAt":"1970-01-01T00:00:00Z"}"#
}
